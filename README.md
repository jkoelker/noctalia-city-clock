# City Clock for Noctalia

City Clock puts one clock on the Noctalia bar. Click it to see local times
and weather for all your saved locations.

![World clocks with the same hour highlighted across five locations](screenshots/world-clocks.png)

Each column represents the same instant. In this example, `09:00` Sunday
in San Francisco is `17:00` in London, `22:45` in Kathmandu, and `02:00`
Monday in Tokyo. The header shows the selected time in UTC.

## Install

Requires Git and [Noctalia Shell](https://noctalia.dev/shell) 5.4 or later
(plugin API 43). With Noctalia running, add this repository as a plugin
source and enable City Clock:

```sh
noctalia msg plugins source add city-clock git https://github.com/jkoelker/noctalia-city-clock.git
noctalia msg plugins enable jkoelker/city-clock
```

For private repository access, Git must be able to authenticate without
a prompt. If you use SSH, replace the HTTPS URL in the first command with
`git@github.com:jkoelker/noctalia-city-clock.git`.

Once the plugin finishes loading, add **City Clock** to your bar from the
widget picker or open the panel directly:

```sh
noctalia msg panel-open jkoelker/city-clock:panel
```

## Add and arrange clocks

Click `+` and choose a search mode:

- **City + weather** searches by city name as you type. Results appear
  after two characters and include the region and local time.
- **Clock only** searches time zones offline. Choose **UTC** or type a
  name like `Melbourne`. If there’s only one match, press Enter to add it.

City Clock uses Noctalia’s language for menus, dates, and city searches.
Changing the language doesn’t rename saved clocks.

<img src="screenshots/clock-only.png" width="440" alt="Clock only search for Melbourne showing the local time in Australia/Melbourne">

The pinned clock appears on the bar and stays at the top of the panel.
Click the pencil to enter edit mode. Drag another clock’s grip to reorder
the list, or click the grip for up and down arrows. Click the checkmark
when you’re done.

In edit mode, use the pin to change the bar clock, the trash can to remove
an entry, or the cloud with a plus to add weather to a clock. **Undo**
restores the last clock you removed, including its position and pin,
until you change the list again.

## Compare hours

The 24-hour timeline centers on the pinned clock’s current hour. Tall
blocks mark working hours, short blocks mark night, and `0` marks
midnight. Dates that differ from the pinned clock’s date appear in a
contrasting color.

Hover over an hour to preview it across all clocks. Click to lock the
column, then click the same column in any row to unlock it. The arrows
above the timeline change days. Click the clock between them to return
to live time.

## Compact view

Middle-click the bar widget and turn off **Panel · 24-hour timeline**.
The narrower panel keeps the clocks and expandable forecasts.

<img src="screenshots/compact.png" width="440" alt="Compact panel showing San Francisco, UTC, London, Kathmandu, and Tokyo without the hourly timeline">

## Weather

Click a city’s weather icon or temperature to open its seven-day forecast.
Hover over the timeline to see conditions for a particular hour.

![London forecast with daily rain chances and temperature ranges](screenshots/forecast.png)

**Peak precip.** is the highest hourly chance of precipitation that day.
Hover over a percentage for the expected amounts of rain and snow.

The temperature bars show each day’s low and high on a shared scale.
The dot marks the current temperature. Hover over a bar for
exact values. In the compact panel, hover over a weekday for the date
and full forecast description.

## Bar and calendar

Hover over the bar widget to see all your clocks. Right-click to open
Noctalia’s calendar. With calendar sync enabled, the panel shows the next
timed event in the pinned clock’s time zone. Click the event to compare
start times, or hover over it to see where it falls outside working hours.

Middle-click the widget to open its settings:

- **Bar:** choose which parts of the pinned clock to show, or select
  **Globe only**.
- **Panel:** show or hide the timeline, local dates, UTC offsets,
  and the next meeting. Working hours default to `09:00`–`17:00` in each
  location. Set the end earlier than the start for an overnight shift.
- **Weather:** hide weather in the panel, show only the daily highs and
  lows instead of range bars, or turn off the cool-to-warm colors.

To open City Clock from Noctalia’s built-in clock, set its right-click
action to `panel-toggle jkoelker/city-clock:panel` or
`panel-toggle jkoelker/city-clock:clocks` for the compact list.
For a compositor keybinding, use the full command:

```sh
noctalia msg panel-toggle jkoelker/city-clock:panel
```

## Data and storage

City searches send the text you type to [Open-Meteo](https://open-meteo.com/).
Forecast requests send the coordinates of saved weather locations.
Hiding weather in the panel doesn’t stop these requests. City Clock uses
Noctalia’s temperature unit and weather refresh interval.

Clocks, order, and pin are saved in `cities.json` in the plugin data
directory, normally `~/.local/state/noctalia/plugins/data/jkoelker/city-clock/`.
