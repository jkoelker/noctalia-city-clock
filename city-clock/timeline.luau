local timeline = {}
local tr = noctalia.tr
local HOUR, DAY = 3600, 86400
local work, night, midnight = "primary/0.32", "on_surface/0.13", "secondary/0.35"
local workStart, workEnd = 9, 17
local CENTER = 12 -- zero-based: 12 hours before, 11 after
local CELL = 16
timeline.width = CELL * 24
local anchor, start, browsing, column, locked, meetingTime
local hoverKey, leaveAt
local cache = {}

function timeline.setWorkHours(first, last)
    workStart, workEnd = first, last
end

local function working(hour)
    if workStart < workEnd then return hour >= workStart and hour < workEnd end
    return hour >= workStart or hour < workEnd
end

function timeline.outsideWork(zone, instant)
    return not working(tonumber(noctalia.formatTime("%H", instant, zone)))
end

function timeline.reset()
    hoverKey, leaveAt, meetingTime = nil, nil, nil
    anchor, start, browsing, column, locked = nil, nil, false, nil, false
    cache = {}
end

function timeline.shift(direction)
    hoverKey, leaveAt, meetingTime = nil, nil, nil
    anchor = anchor + direction * DAY
    start = start + direction * DAY
    browsing = true
end

function timeline.hover(state, key)
    if locked then return false end
    if state == "true" then
        local previous = column
        hoverKey, leaveAt = key, nil
        column = tonumber(key:match(":(%d+)$"))
        if column ~= previous then meetingTime = nil end
        return column ~= previous
    end
    -- Moving to the adjacent cell sends leave before enter. Keep the preview
    -- until the pointer has stayed off the timeline for a few frames.
    if key == hoverKey then
        leaveAt = noctalia.nowMs() + 65
    end
    return false
end

function timeline.pendingLeave()
    return leaveAt ~= nil
end

function timeline.expireHover(now)
    if not leaveAt or now < leaveAt then return false end
    column, hoverKey, leaveAt, meetingTime = nil, nil, nil, nil
    return true
end

function timeline.comparing()
    return browsing or column ~= nil
end

function timeline.isLocked()
    return locked
end

local function center(instant, zone)
    anchor = instant
    local minute = tonumber(noctalia.formatTime("%M", anchor, zone))
    start = anchor - anchor % 60 - minute * 60 - CENTER * HOUR
end

function timeline.instant(now, zone)
    -- Freeze the axis during a preview, including across an hour rollover.
    if not timeline.comparing() then center(now, zone) end
    return meetingTime or (column and start + column * HOUR) or anchor
end

function timeline.meetingColumn(instant)
    if not instant then return nil end
    local index = math.floor((instant - start) / HOUR)
    if index >= 0 and index < 24 then return index end
end

function timeline.previewMeeting(instant, zone)
    -- Preserve the visible strip if the meeting is already on it, but
    -- compare the exact start (e.g. 10:45), not the beginning of its tile.
    local index = timeline.meetingColumn(instant)
    if not index then center(instant, zone) end
    column, locked, meetingTime = index or CENTER, true, instant
    hoverKey, leaveAt = nil, nil
end

function timeline.selectedMeeting()
    return meetingTime
end

function timeline.offset(zone, instant)
    local stamp = noctalia.formatTime("%Z %z", instant, zone)
    local abbr, sign, hours, minutes = stamp:match("^(.-) ([+-])(%d%d)(%d%d)$")
    if not abbr then return stamp end
    if hours == "00" and minutes == "00" then return abbr end
    local offset = (sign == "-" and "−" or "+") .. tonumber(hours)
    if minutes ~= "00" then offset = offset .. ":" .. minutes end
    if abbr:match("^[+-]") or minutes ~= "00" then return "UTC" .. offset end
    return abbr .. " " .. tr("hourOffset", { offset = offset })
end

-- Each column is the same instant in every row. Project each one separately
-- so skipped/repeated local hours and fractional UTC offsets stay aligned.
local function hoursFor(zone)
    -- A meeting at :45 can fall in the next local hour in a fractional
    -- zone. Project every tile at that minute while the meeting is selected.
    local origin = meetingTime and meetingTime - column * HOUR or start
    local entry = cache[zone]
    if not entry or entry.start ~= origin then
        entry = { start = origin }
        for i = 0, 23 do
            entry[i] = tonumber(noctalia.formatTime("%H", origin + i * HOUR, zone))
        end
        cache[zone] = entry
    end
    return entry
end

local function tile(hour, active, marked)
    local fill, height, color = "on_surface/0.17", 25, "on_surface"
    if active then
        fill, height, color = "primary", column and 40 or 35, "on_primary"
    elseif hour == 0 then
        fill = midnight
    elseif working(hour) then
        fill, height = work, 30
    elseif hour < 7 or hour >= 22 then
        fill, height = night, 20
    end
    return ui.row({ width = active and CELL or CELL - 1, height = marked and math.min(height, 36) or height,
        fill = fill, radius = 3, align = "center", justify = "center" }, {
        ui.label({ text = tostring(hour), color = color, fontWeight = active and "bold" or "medium",
            fontFamily = "monospace", maxLines = 1, fontSize = active and column and 10 or 9 }),
    })
end

function timeline.strip(city, render, meetingIndex, outside)
    local selected = column or CENTER
    local hours = hoursFor(city.zone)
    local cells = {}
    for i = 0, 23 do
        -- The hit area is fixed even when the selected tile grows.
        local marked = i == meetingIndex
        local children = { tile(hours[i], i == selected, marked) }
        if marked then
            table.insert(children, ui.box({ width = 11, height = 3, radius = 1,
                fill = outside and "secondary" or "primary" }))
        end
        cells[i + 1] = ui.column({ key = city.id .. ":" .. i, width = CELL, height = 42,
            align = "center", justify = "center", gap = marked and 2 or 0, onHover = "onHourHover",
            onClick = function()
                hoverKey, leaveAt = nil, nil
                locked = not locked or column ~= i
                if column ~= i then column, meetingTime = i, nil end
                render()
            end,
        }, children)
    end
    return ui.row({ align = "center", width = timeline.width }, cells)
end

function timeline.legend()
    local items = {}
    for _, item in ipairs({ { work, "working" }, { night, "night" }, { midnight, "midnight" } }) do
        table.insert(items, ui.row({ gap = 5, align = "center" }, {
            ui.box({ width = 10, height = 10, radius = 2, fill = item[1] }),
            ui.label({ text = tr(item[2]), fontSize = 12, color = "on_surface_variant" }),
        }))
    end
    return ui.row({ gap = 12, align = "center" }, items)
end

return timeline
