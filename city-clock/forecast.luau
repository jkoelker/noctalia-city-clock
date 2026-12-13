local display = require("./display.luau")
local tr = noctalia.tr
local muted = "on_surface_variant"
local weekdayWidth = 66
local wideLayout = { day = 140, condition = 137, precip = 116, degree = 40, track = 184 }
local narrowLayout = { day = weekdayWidth, condition = 99, precip = 64, degree = 36, track = 56 }
local wideNumbers = { day = 140, condition = 197, precip = 116, degree = 56 }
local narrowNumbers = { day = weekdayWidth, condition = 119, precip = 64, degree = 47 }
local dayHeight = 26
local summaryHeight = 32

local function label(text, color, size, bold, limit)
    return ui.label({ text = text, color = color or "on_surface", fontSize = size or 13,
        fontWeight = bold and "bold" or "normal", maxWidth = limit, maxLines = 1 })
end

local function field(width, child, align, tooltip)
    return ui.row({ width = width, align = "center", justify = align or "start", tooltip = tooltip }, { child })
end

local function metric(icon, text, hint, color, width)
    return ui.row({ width = width, align = "center", gap = 5, tooltip = hint }, {
        ui.glyph({ name = icon, size = 15, color = color or muted }),
        label(text, color, 13, false, width - 20),
    })
end

local function percent(value)
    return type(value) == "number" and tr("percent", { value = value }) or "—"
end

local function amount(value, snow, imperial)
    if type(value) ~= "number" then return "—" end
    -- Open-Meteo reports liquid water in millimetres and snow depth in centimetres.
    if imperial then value = value / (snow and 2.54 or 25.4) end
    local text = value > 0 and value < 0.01 and "<0.01" or string.format("%.2f", value):gsub("%.?0+$", "")
    return tr(imperial and "inches" or snow and "centimeters" or "millimeters",
        { value = text:gsub("%.", tr("decimalSeparator")) })
end

local function precipitation(condition, probability, rain, showers, snow, imperial, layout)
    local liquid = type(rain) == "number" and type(showers) == "number" and rain + showers
    local totals = {}
    if liquid ~= 0 or snow == 0 then
        table.insert(totals, tr("rain") .. ": " .. amount(liquid, false, imperial))
    end
    if snow ~= 0 or liquid == 0 then
        table.insert(totals, tr("snow") .. ": " .. amount(snow, true, imperial))
    end
    local hint = table.concat(totals, "\n")
    local color = type(probability) == "number" and probability >= 20 and "primary" or muted
    local icons
    if condition == "freezingRain" or condition == "freezingDrizzle" then
        icons = {
            ui.glyph({ name = "droplet", size = 12, color = color }),
            ui.glyph({ name = "snowflake", size = 12, color = color }),
        }
    else
        local glyph = condition == "snow" and "snowflake" or condition == "storm" and "bolt" or "droplet"
        icons = { ui.glyph({ name = glyph, size = 15, color = color }) }
    end
    -- Anchor the tooltip to the cell, not the variable-width text or glyphs.
    return ui.row({ width = layout and layout.precip or narrowLayout.precip,
        height = layout and dayHeight or summaryHeight, align = "center", justify = "center", tooltip = hint }, {
        ui.row({ width = 24, align = "center", justify = "center" }, icons),
        field(40, label(percent(probability), color), "end"),
    })
end

local function wind(speed, imperial)
    if type(speed) ~= "number" then return "—" end
    if imperial then speed = speed / 1.609344 end
    return tr(imperial and "windImperial" or "windMetric", { value = math.floor(speed + 0.5) })
end

local function nextSun(daily, now)
    for i = 1, #daily.time do
        local rise, set = daily.sunrise[i], daily.sunset[i]
        if type(rise) == "number" and rise > now then return "sunrise", rise end
        if type(set) == "number" and set > now then return "sunset", set end
    end
end

-- Use absolute hourly intervals, not the hour printed on the tile. Local
-- hours can repeat, and the pinned zone may have a different minute offset.
local function hourIndex(hourly, instant)
    if not hourly or not hourly.time[1] then return nil end
    local index = 1 + math.floor((instant - hourly.time[1]) / 3600)
    if type(hourly.temperature_2m[index]) == "number" then return index end
end

local function summary(report, zone, now, preview, imperial, wide)
    local hourly, current = report.hourly, report.current
    local index = hourIndex(hourly, preview or now)
    local row = { align = "center", gap = wide and 10 or 6, height = summaryHeight, paddingH = 9,
        radius = 6, fill = preview and "primary/0.10" or "on_surface/0.06" }
    local title, feels, speed
    if preview then
        title = display.clock(zone, preview)
        if wide then title = tr("hourPreview") .. " · " .. title end
        if not index then
            return ui.row(row, { label(title, "primary", 13, true), label(tr("noHour"), muted) })
        end
        title = title .. " · " .. display.temperature(hourly.temperature_2m[index], imperial)
        feels, speed = hourly.apparent_temperature[index], hourly.wind_speed_10m[index]
    else
        local _, condition = display.condition(current.weather_code, current.is_day)
        title = tr("current") .. " · " .. tr(condition)
        feels, speed = current.apparent_temperature, current.wind_speed_10m
    end
    -- Keep the metrics on the same columns as the pointer crosses hours.
    local titleWidth = wide and 212 or 140
    local feelsWidth = wide and 124 or 116
    local apparent = tr("feels", { temperature = display.temperature(feels, imperial) })
    local parts = {
        field(titleWidth, label(title, preview and "primary" or "on_surface", 13, true, titleWidth)),
        field(feelsWidth, label(apparent, muted, 13, false, feelsWidth)),
        metric("wind", wind(speed, imperial), tr("wind"), nil, wide and 106 or 92),
    }
    if wide and index then
        local glyph, condition = display.condition(hourly.weather_code[index], hourly.is_day[index])
        table.insert(parts, precipitation(condition, hourly.precipitation_probability[index],
            hourly.rain[index], hourly.showers[index], hourly.snowfall[index], imperial))
        if preview then
            table.insert(parts, metric(glyph, tr(condition), nil, "primary", 158))
        end
    end
    if wide and not preview then
        local event, time = nextSun(report.daily, now)
        if event then
            local text = tr(event) .. " " .. display.clock(zone, time)
            table.insert(parts, metric(event, text, display.date(zone, time) .. " · " .. text, nil, 158))
        end
    end
    if wide then row.justify = "space_between" end
    return ui.row(row, parts)
end

-- Tint a cool-to-warm ramp with the shell accent, keeping lighter stops on
-- dark surfaces. Sample once per weekly column, not per day or degree.
local darkStops = { { 84, 161, 255 }, { 85, 220, 192 }, { 255, 204, 95 }, { 255, 125, 91 } }
local lightStops = { { 38, 98, 199 }, { 0, 133, 117 }, { 190, 122, 0 }, { 193, 61, 37 } }

local function gradient(count, accent, dark)
    local stops = dark and darkStops or lightStops
    local red = tonumber(accent:sub(2, 3), 16)
    local green = tonumber(accent:sub(4, 5), 16)
    local blue = tonumber(accent:sub(6, 7), 16)
    local function channel(a, b, t, tint)
        return math.floor((a + (b - a) * t) * 0.82 + tint * 0.18 + 0.5)
    end
    local colors = {}
    for i = 1, count do
        local position = (i - 1) * (#stops - 1) / (count - 1)
        local start = math.min(math.floor(position), #stops - 2)
        local a, b, t = stops[start + 1], stops[start + 2], position - start
        colors[i] = string.format("#%02x%02x%02x",
            channel(a[1], b[1], t, red), channel(a[2], b[2], t, green), channel(a[3], b[3], t, blue))
    end
    return colors
end

local function weeklyScale(width, daily, accent, dark)
    local low, high = daily.temperature_2m_min, daily.temperature_2m_max
    local minimum, maximum = math.huge, -math.huge
    for i = 1, #daily.time do
        if type(low[i]) == "number" and type(high[i]) == "number" then
            minimum = math.min(minimum, low[i])
            maximum = math.max(maximum, high[i])
        end
    end
    local step = width == wideLayout.track and 8 or 5
    return { width = width, minimum = minimum, span = maximum - minimum, step = step,
        colors = accent and gradient(math.ceil(width / step), accent, dark) }
end

local function position(scale, value)
    if scale.span <= 0 then return scale.width / 2 end
    return math.floor(scale.width * (value - scale.minimum) / scale.span + 0.5)
end

local function band(parts, scale, left, right, color)
    -- Clip the first and last sections to the day's endpoints. The same
    -- temperature always lands in the same color column across the week.
    local x = left
    while x < right do
        local edge, fill = right, color
        if scale.colors then
            local index = math.floor(x / scale.step) + 1
            edge, fill = math.min(right, index * scale.step), scale.colors[index]
        end
        table.insert(parts, ui.box({ width = edge - x, height = 5, fill = fill,
            radius = not scale.colors and 3 or (x == left or edge == right) and 1 or 0 }))
        x = edge
    end
end

local function rangeBar(scale, low, high, selected, current, imperial)
    local parts = {}
    local track = "on_surface/0.14"
    local hint = tr("low") .. " " .. display.temperature(low, imperial)
        .. " · " .. tr("high") .. " " .. display.temperature(high, imperial)
    if type(low) == "number" and type(high) == "number" then
        local left, right = position(scale, low), position(scale, high)
        if right - left < 4 then
            left = math.max(0, math.min(scale.width - 4, math.floor((left + right) / 2) - 2))
            right = left + 4
        end
        local color = selected and "primary" or "primary/0.65"
        local dot
        if type(current) == "number" then
            local center = math.max(left, math.min(right, position(scale, current)))
            dot = math.max(0, math.min(scale.width - 10, center - 5))
            left = math.min(left, dot)
        end
        if left > 0 then table.insert(parts, ui.box({ width = left, height = 5, radius = 2, fill = track })) end
        if dot then
            band(parts, scale, left, dot, color)
            table.insert(parts, ui.box({ width = 10, height = 10, radius = 5,
                fill = "on_surface", border = "surface_container", borderWidth = 2 }))
            left = dot + 10
            hint = hint .. " · " .. tr("current") .. " " .. display.temperature(current, imperial)
        end
        band(parts, scale, left, right, color)
        local remaining = scale.width - math.max(left, right)
        if remaining > 0 then
            table.insert(parts, ui.box({ width = remaining, height = 5, radius = 2, fill = track }))
        end
    else
        table.insert(parts, ui.box({ width = scale.width, height = 5, radius = 2, fill = track }))
    end
    -- The dot needs more vertical space than the track. Use the whole cell
    -- for layout and hit testing so it isn't squeezed to the track height.
    return ui.row({ width = scale.width, height = dayHeight, align = "center", tooltip = hint }, parts)
end

local function week(options)
    local daily, zone, wide, imperial = options.daily, options.zone, options.wide, options.imperial
    local layout = wide and wideLayout or narrowLayout
    if not options.showRanges then layout = wide and wideNumbers or narrowNumbers end
    local low, high = daily.temperature_2m_min, daily.temperature_2m_max
    local headings = {
        field(layout.day, label(tr(wide and "week" or "days"), muted, 11)),
        field(layout.condition, label(tr("conditions"), muted, 11)),
        field(layout.precip, label(tr(wide and "peak" or "peakShort"), muted, 11), "center", tr("peakHint")),
        field(layout.degree, label(tr("low"), muted, 11), "end"),
    }
    local scale
    if layout.track then
        scale = weeklyScale(layout.track, daily, options.accent, options.dark)
        local units = tr(imperial and "fahrenheit" or "celsius")
        local title = wide and tr("temperature") .. " · " .. units or units
        table.insert(headings, field(layout.track, label(title, muted, 11), "center", tr("rangeHint")))
    end
    local highAlign = scale and "start" or "end"
    table.insert(headings, field(layout.degree, label(tr("high"), muted, 11), highAlign))
    local rows = { ui.row({ height = 23, paddingH = 7, align = "center", justify = "space_between" }, headings) }
    for i, timestamp in ipairs(daily.time) do
        -- Use the middle of the forecast day so DST cannot move its label to yesterday.
        local noon = timestamp + 43200
        local date = noctalia.formatTime("%Y-%m-%d", noon, zone)
        local active, today = date == options.selected, date == options.today
        local parts = display.dateParts(zone, noon)
        local name = today and tr("today") or parts.weekday
        local dateParts = {
            field(weekdayWidth, label(name, (active or today) and "primary" or "on_surface", 13, true, weekdayWidth)),
        }
        if wide then table.insert(dateParts, label(parts.date, muted, 12, false, layout.day - weekdayWidth)) end
        local glyph, condition = display.condition(daily.weather_code[i])
        local detail = tr(condition)
        local chance = precipitation(condition, daily.precipitation_probability_max[i],
            daily.rain_sum[i], daily.showers_sum[i], daily.snowfall_sum[i], imperial, layout)
        local dayHint
        if not wide then dayHint = tr("date", parts) .. " · " .. detail end
        local cells = {
            ui.row({ width = layout.day, height = dayHeight, align = "center", tooltip = dayHint }, dateParts),
            ui.row({ width = layout.condition, align = "center", gap = 6 }, {
                ui.glyph({ name = glyph, size = 16, color = muted }),
                label(detail, nil, 13, false, layout.condition - 22),
            }),
            chance,
            field(layout.degree, label(display.temperature(low[i], imperial, options.showRanges), muted), "end"),
        }
        if scale then
            table.insert(cells, rangeBar(scale, low[i], high[i], active, today and options.current, imperial))
        end
        local maximum = display.temperature(high[i], imperial, options.showRanges)
        table.insert(cells, field(layout.degree, label(maximum, nil, 13, true), highAlign))
        table.insert(rows, ui.row({ height = dayHeight, paddingH = 7, align = "center", justify = "space_between",
            radius = 5, fill = active and "primary/0.12" or nil }, cells))
    end
    return ui.column({}, rows)
end

-- Reuse the seven rows while scrubbing within one local day.
local cached
return function(report, zone, preview, imperial, wide, showRanges, coloredRanges)
    local now = os.time()
    local today = noctalia.formatTime("%Y-%m-%d", now, zone)
    local selected = preview and noctalia.formatTime("%Y-%m-%d", preview, zone) or today
    local current = showRanges and report.current.temperature_2m
    local accent = showRanges and coloredRanges and noctalia.getColor("primary")
    local dark = accent and noctalia.isDarkMode()
    if not cached or cached.daily ~= report.daily or cached.zone ~= zone or cached.today ~= today
        or cached.selected ~= selected or cached.imperial ~= imperial or cached.wide ~= wide
        or cached.current ~= current or cached.showRanges ~= showRanges or cached.accent ~= accent or cached.dark ~= dark then
        cached = { daily = report.daily, zone = zone, today = today, selected = selected, imperial = imperial,
            wide = wide, current = current, showRanges = showRanges, accent = accent, dark = dark }
        cached.rows = week(cached)
    end
    return ui.column({ gap = 4, paddingH = 4 }, {
        ui.box({ height = 1, fill = "on_surface/0.12" }),
        summary(report, zone, now, preview, imperial, wide), cached.rows,
    })
end
