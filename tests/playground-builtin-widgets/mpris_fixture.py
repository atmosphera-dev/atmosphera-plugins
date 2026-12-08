"""Guest-only MPRIS peer. Quickshell discovers it on the real session bus."""
import asyncio

from dbus_next import Variant
from dbus_next.aio import MessageBus
from dbus_next.constants import PropertyAccess, RequestNameReply
from dbus_next.service import ServiceInterface, dbus_property, method


class Identity(ServiceInterface):
    def __init__(self):
        super().__init__('org.mpris.MediaPlayer2')

    @dbus_property(access=PropertyAccess.READ)
    def Identity(self) -> 's':
        return 'Cohort Test Player'


class Player(ServiceInterface):
    def __init__(self):
        super().__init__('org.mpris.MediaPlayer2.Player')
        self.status = 'Playing'

    @dbus_property(access=PropertyAccess.READ)
    def PlaybackStatus(self) -> 's':
        return self.status

    @dbus_property(access=PropertyAccess.READ)
    def Metadata(self) -> 'a{sv}':
        return {'mpris:trackid': Variant('o', '/Cohort/Track'), 'mpris:length': Variant('x', 180000000),
                'xesam:title': Variant('s', 'Spectrum Fixture'), 'xesam:artist': Variant('as', ['Fixture Artist'])}

    @dbus_property(access=PropertyAccess.READ)
    def CanControl(self) -> 'b':
        return True

    @dbus_property(access=PropertyAccess.READ)
    def CanPause(self) -> 'b':
        return True

    @dbus_property(access=PropertyAccess.READ)
    def CanPlay(self) -> 'b':
        return True

    @dbus_property(access=PropertyAccess.READ)
    def Position(self) -> 'x':
        return 15000000

    @method()
    def PlayPause(self):
        self.status = 'Paused' if self.status == 'Playing' else 'Playing'
        self.emit_properties_changed({'PlaybackStatus': self.status})


async def main():
    bus = await MessageBus().connect()
    for interface in (Identity(), Player()):
        bus.export('/org/mpris/MediaPlayer2', interface)
    result = await bus.request_name('org.mpris.MediaPlayer2.CohortFixture')
    if result != RequestNameReply.PRIMARY_OWNER:
        raise RuntimeError(result)
    print('MPRIS ready', flush=True)
    await bus.wait_for_disconnect()


if __name__ == '__main__':
    asyncio.run(main())
