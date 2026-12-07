# Clock and Calendar

Install **Clock and Calendar** from Plugins. In QML Playground, open `+`
and search for `calendar`. The bar clock (`BarWidget.qml`), desktop clock
(`DesktopWidget.qml`), and Control Center example (`ControlCenterWidget.qml`)
have their own source files.

`Panel.qml` is editable but does not live-preview. Its
`CalendarMonthCard.qml` helper acquires and releases the installed shell's
appointment query and can open GNOME Calendar when you click a date. The
helper is not a separate placement. Apply your edits to disk, then open
the installed Calendar from the bar clock to see them.

Adapted from Atmosphera at
[`3a58344`](https://github.com/atmosphera-dev/atmosphera/tree/3a58344a1376c44ec13769cf5eef62de56e32330):
`Modules/Bar/Widgets/Clock.qml`, `Modules/Panels/Clock/ClockPanel.qml`,
`Modules/Cards/CalendarHeaderCard.qml`, `Modules/Cards/CalendarMonthCard.qml`,
`Modules/DesktopWidgets/Widgets/DesktopClock.qml`, and the bar and desktop
`WidgetSettings/ClockSettings.qml` editors. Copyright Atmosphera and
Noctalia contributors; [GPL-3.0-only](../LICENSE).
