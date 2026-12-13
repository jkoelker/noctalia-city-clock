local display = require("./display.luau")
local snapshot = noctalia.state.get("snapshot") or {}

-- Panels are separate entries: pass the opening widget's presentation settings.
local function publishOptions()
    noctalia.state.set("panelOptions", {
        dates = noctalia.getConfig("show_dates"), offsets = noctalia.getConfig("show_offsets"),
        meetings = noctalia.getConfig("show_meetings"), weather = noctalia.getConfig("show_weather"),
        ranges = noctalia.getConfig("show_ranges"), colored = noctalia.getConfig("colored_ranges"),
        workStart = noctalia.getConfig("work_start"), workEnd = noctalia.getConfig("work_end"),
    })
end

local function render()
    local imperial = noctalia.getSetting("weather.unit") == "imperial"
    local rows = {}
    local parts = {}
    local now = os.time()
    for _, city in ipairs(snapshot.cities or {}) do
        local time = display.clock(city.zone, now)
        local report = snapshot.weather[tostring(city.id)]
        local current = report and report.current
        local temperature = city.lat and display.temperature(current and current.temperature_2m, imperial)
        -- Native tooltip values are right-aligned and monospaced. Reserve the
        -- same suffix for every clock, including UTC, when weather is present.
        local value = time
        if snapshot.hasWeather then
            local reading = temperature or ""
            value = time .. string.rep(" ", 7 - utf8.len(reading)) .. reading
        end
        table.insert(rows, { key = city.name, value = value })

        if city.pinned and not barWidget.isVertical() and not noctalia.getConfig("compact") then
            if noctalia.getConfig("show_icon") then
                local glyph = "world"
                if not city.lat then glyph = "clock"
                elseif snapshot.failure then glyph = "cloud-off"
                elseif current then glyph = display.condition(current.weather_code, current.is_day) end
                table.insert(parts, ui.glyph({ name = glyph }))
            end
            if noctalia.getConfig("show_name") then table.insert(parts, ui.label({ text = city.name })) end
            if noctalia.getConfig("show_time") then table.insert(parts, ui.label({ text = time })) end
            if temperature and noctalia.getConfig("show_temperature") then
                table.insert(parts, ui.label({ text = temperature }))
            end
        end
    end
    if snapshot.failure then
        table.insert(rows, { key = "Open-Meteo", value = noctalia.tr(snapshot.failure) })
    end
    if #parts == 0 then table.insert(parts, ui.glyph({ name = "world" })) end
    barWidget.render(ui.row({ gap = 6, align = "center" }, parts))
    barWidget.setTooltip(#rows > 0 and rows or noctalia.tr("add"))
    noctalia.setUpdateInterval(60000 - noctalia.nowMs() % 60000)
end

noctalia.state.watch("snapshot", function(value) snapshot = value; render() end)
function onClick()
    publishOptions()
    local panelId = noctalia.getConfig("show_timeline") and "panel" or "clocks"
    noctalia.togglePanel("jkoelker/city-clock:" .. panelId)
end

function update() render() end
function onConfigChanged()
    publishOptions()
    render()
end
onConfigChanged()
