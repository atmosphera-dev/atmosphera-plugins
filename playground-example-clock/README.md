# Clock and Calendar

Requires Atmosphera 0.14.1. Install **Clock and Calendar** from Plugins. In QML Playground, open `+`
and search for `calendar`. The bar clock (`BarWidget.qml`), desktop clock
(`DesktopWidget.qml`), and Control Center example (`ControlCenterWidget.qml`)
have their own source files.

`Panel.qml` requests appointments from the host as you navigate months.
You can edit the panel in QML Playground, but its live preview is refused
because clicking a date can launch GNOME Calendar. Apply your edits, then
open Calendar from the bar clock to see them.

Adapted from Atmosphera at
[`3a58344`](https://github.com/atmosphera-dev/atmosphera/tree/3a58344a1376c44ec13769cf5eef62de56e32330):
`Modules/Bar/Widgets/Clock.qml`, `Modules/Panels/Clock/ClockPanel.qml`,
`Modules/Cards/CalendarHeaderCard.qml`, `Modules/Cards/CalendarMonthCard.qml`,
`Modules/DesktopWidgets/Widgets/DesktopClock.qml`, and the bar and desktop
`WidgetSettings/ClockSettings.qml` editors. Copyright Atmosphera and
Noctalia contributors; [GPL-3.0-only](../LICENSE).

The Weather card and its shaders are copied from Atmosphera
[`df6527a`](https://github.com/atmosphera-dev/atmosphera/tree/df6527a3c1284104403c796cb08c1ec005e3860f).
