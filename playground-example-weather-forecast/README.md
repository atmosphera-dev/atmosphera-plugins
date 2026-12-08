# Weather Forecast

Install **Weather Forecast** from Settings -> Plugins. Place it in Desktop Widgets
and use the placed widget's settings for its background and rounded corners.
Open **Weather forecast** through the plugin's panel action. The desktop and
forecast use the shell's configured location, units, and weather preferences.

The separate **Weather** Playground example still provides its offline sample
bar and sample forecast.

Search for `weather` in QML Playground and choose **Weather Forecast**.
Edit `DesktopWidget.qml` for the desktop view or `Panel.qml` and `WeatherCard.qml`
for the forecast. Live readings depend on the running shell's weather data.

Shell services used where no plugin API exists:

| Service | Use |
|---|---|
| `qs.Services.Location.LocationService` | Read `data.weather`, `locationConfigured`, and `taliaWeatherMascotActive`; use `weatherSymbolFromCode()`, `taliaWeatherImageFromCode()` and `celsiusToFahrenheit()`. No service writes. |

Adapted from Atmosphera
[`6ce58cd`](https://github.com/atmosphera-dev/atmosphera/tree/6ce58cd6f1491c83d0d589909686ed8cb323fb6c):
`Modules/DesktopWidgets/Widgets/DesktopWeather.qml`,
`Modules/Panels/Settings/DesktopWidgets/WidgetSettings/WeatherSettings.qml`,
`Modules/Cards/WeatherCard.qml` and its Weather shaders. Copyright Atmosphera
and Noctalia contributors; [GPL-3.0-only](../LICENSE).
