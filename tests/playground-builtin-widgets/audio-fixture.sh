#!/bin/bash
# Guest-only setup; one default virtual output and microphone, and real playback.
set -euo pipefail
deps=$1
export XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
for i in {1..15}; do pactl info && break; sleep 1; done
pactl load-module module-null-sink sink_name=cohort_audio_sink sink_properties=device.description=Cohort_Output
pw-cli create-node adapter '{factory.name=support.null-audio-sink node.name=cohort_microphone node.description=Cohort_Input media.class=Audio/Source object.linger=true audio.position=[ FL FR ]}'
for i in {1..15}; do pactl get-source-volume cohort_microphone && break; sleep 1; done
pactl set-default-sink cohort_audio_sink
pactl set-default-source cohort_microphone
pactl set-sink-volume cohort_audio_sink 40%
pactl set-source-volume cohort_microphone 45%
pactl set-sink-mute cohort_audio_sink 0
pactl set-source-mute cohort_microphone 0
pactl info
wpctl status

python3 - "$deps/tone.raw" <<'PY'
import math, struct, sys
with open(sys.argv[1], 'wb') as target:
    target.write(b''.join(struct.pack('<h', round(14000 * math.sin(2 * math.pi * 440 * n / 48000)))
                          for n in range(48000)))
PY
systemd-run --user --unit=cohort4-tone --collect --setenv=TMPDIR --setenv=TMP --setenv=TEMP \
    bash -c 'while cat "$1"; do :; done | pacat --playback --device=cohort_audio_sink --client-name="Cohort Tone" --stream-name="Cohort Tone" --channels=1 --rate=48000 --format=s16le' -- "$deps/tone.raw"
systemd-run --user --unit=cohort4-mpris --collect --setenv=TMPDIR --setenv=TMP --setenv=TEMP \
    --setenv="PYTHONPATH=$deps/dbus_next-0.2.3-py3-none-any.whl" python3 -B "$(dirname "$0")/mpris_fixture.py"
for i in {1..30}; do
    if busctl --user get-property org.mpris.MediaPlayer2.CohortFixture /org/mpris/MediaPlayer2 \
        org.mpris.MediaPlayer2.Player Metadata; then
        pactl list short sink-inputs
        exit 0
    fi
    sleep 1
done
journalctl --user -u cohort4-tone -u cohort4-mpris --no-pager -n 40
exit 1
