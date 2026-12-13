local display = require("./display.luau")
local picker = require("./picker.luau")
local timeline = require("./timeline.luau")
local forecast = require("./forecast.luau")
local tr = noctalia.tr
local view = {}
local showTimeline
-- Match the native scroll viewport inset on the fixed row and headings.
local SCROLL_INSET = 4
-- Reserve the scrollbar even when the list fits, so all rows keep the same hour axis.
local GRIP_WIDTH, CONTROLS_WIDTH = 20, 98
local NAME_WIDTH, CLOCK_WIDTH, COMPACT_CLOCK_WIDTH = 168, 72, 96
local snapshot = noctalia.state.get("snapshot") or {}
local options = noctalia.state.get("panelOptions") or {}
local opened, editing = false, false
local expanded, moving, meeting, meetingStart, dismissed
local hovered, leaveRowAt
local render

local function icon(glyph, hint, action, selected)
    return ui.button({ glyph = glyph, tooltip = tr(hint), controlSize = "sm", variant = "ghost",
        onClick = action, selected = selected == true })
end

local function caption(text, color)
    return ui.label({ text = text, fontSize = 12, color = color or "on_surface_variant", maxLines = 1 })
end

local function send(action, id, slot)
    local city = (action == "add" or action == "upgrade") and id or nil
    noctalia.state.set("command", { action = action, id = city and city.id or id, slot = slot, city = city, nonce = noctalia.nowMs() })
end

local function insertionSlot(index)
    return ui.dropZone({
        key = "slot" .. index, accepts = { "city" }, value = tostring(index),
        height = 4, hitSlop = 32, expandOnDrag = true,
        onDrop = function(payload, value)
            moving = nil
            send("move", tonumber(payload) or payload, tonumber(value))
        end,
    })
end

local function openCalendar()
    noctalia.runAsync({ "noctalia", "msg", "panel-open", "control-center", "calendar" })
end

local function addClock(city)
    editing, moving, expanded = false, nil, nil
    picker.open(city)
    render()
end

-- Nested controls own their own hover events. Defer leaving the card until
-- the next target has had a chance to claim the same row.
local function trackRow(state, id)
    if state == "true" then
        leaveRowAt = nil
        if hovered == id then return false end
        hovered = id
        return true
    elseif hovered == id then
        leaveRowAt = noctalia.nowMs() + 65
        panel.setNeedsFrameTick(true)
    end
    return false
end

local function rowHover(state, key)
    if opened and trackRow(state, key:sub(5)) then render() end
end

local function rowControls(city, index, report, imperial)
    if moving == city.id then
        return {
            ui.button({ glyph = "arrow-up", variant = "ghost", controlSize = "sm",
                tooltip = tr("up"), enabled = index > 2, onClick = function() send("move", city.id, index - 1) end }),
            ui.button({ glyph = "arrow-down", variant = "ghost", controlSize = "sm",
                tooltip = tr("down"), enabled = index < #snapshot.cities, onClick = function() send("move", city.id, index + 2) end }),
        }
    end
    if editing then
        local controls = {}
        if not city.lat then
            table.insert(controls, icon("cloud-plus", "upgrade", function() addClock(city) end))
        end
        table.insert(controls, icon("pin", "pin", function() send("pin", city.id) end, city.pinned))
        table.insert(controls, icon("trash", "remove", function()
            moving, dismissed = nil, nil
            send("remove", city.id)
        end))
        return controls
    end
    if not city.lat or options.weather == false then return {} end
    local current = report and report.current
    local glyph, description = display.condition(current and current.weather_code, current and current.is_day)
    local children = {
        ui.glyph({ name = glyph, size = 18, color = "secondary" }),
        ui.row({ width = 42, align = "center", justify = "end" }, {
            ui.label({ text = display.temperature(current and current.temperature_2m, imperial), fontSize = 14 }),
        }),
    }
    local hint = tr(description)
    local toggle
    if report and report.daily then
        table.insert(children, ui.glyph({ name = expanded == city.id and "chevron-up" or "chevron-down",
            size = 16, color = "on_surface_variant" }))
        hint = hint .. " · " .. tr("forecast")
        toggle = function()
            expanded = expanded ~= city.id and city.id or nil
            render()
        end
    end
    return { ui.row({ key = "met:" .. city.id, width = 94, height = 40, paddingH = 5,
        align = "center", gap = 4, tooltip = hint, onClick = toggle, onHover = rowHover }, children) }
end

local function cityCard(city, index, instant, imperial, pinnedDate, meetingIndex)
    local report = snapshot.weather[tostring(city.id)]
    local clock = display.clock(city.zone, instant)
    local active = hovered == tostring(city.id)
    local grip
    if city.pinned then
        grip = ui.column({ width = GRIP_WIDTH, align = "center" }, {
            ui.glyph({ name = "pin", size = 16, color = "primary" }),
        })
    elseif #snapshot.cities > 2 then
        grip = ui.dragSource({
            key = "grip" .. city.id, dragType = "city", payload = tostring(city.id),
            previewAncestor = 2, liftFromLayout = true,
            width = GRIP_WIDTH, height = 40, align = "center", justify = "center", tooltip = tr("move"),
            onClick = function()
                moving = moving ~= city.id and city.id or nil
                render()
            end,
        }, { ui.column({ key = "dot:" .. city.id, width = GRIP_WIDTH, height = 40,
            align = "center", justify = "center", onHover = rowHover }, {
            ui.glyph({ name = "grip-vertical", size = 16, color = "on_surface_variant",
                opacity = (active or editing or moving == city.id) and 1 or 0 }),
        }) })
    else
        grip = ui.spacer({ width = GRIP_WIDTH, flexGrow = 0 })
    end
    local name = { ui.label({ text = city.name, fontSize = 15, fontWeight = "bold", maxLines = 1,
        maxWidth = NAME_WIDTH - 4 }) }
    local time = { ui.label({ text = clock, fontSize = showTimeline and (#clock > 5 and 14 or 16) or 18,
        fontWeight = "bold", color = "primary" }) }
    local hint = city.name .. " · " .. city.zone
    if options.dates ~= false then
        local date = display.date(city.zone, instant)
        local other = date ~= pinnedDate
        table.insert(name, caption(date, other and "secondary" or nil))
        if other then hint = hint .. "\n" .. tr("otherDay") end
    end
    if options.offsets ~= false then table.insert(time, caption(timeline.offset(city.zone, instant))) end
    local line = {
        grip,
        ui.column({ key = "loc:" .. city.id, gap = 2, width = NAME_WIDTH,
            tooltip = hint, onHover = rowHover }, name),
        ui.column({ gap = 2, width = showTimeline and CLOCK_WIDTH or COMPACT_CLOCK_WIDTH }, time),
    }
    if showTimeline then
        local outside = meetingIndex and timeline.outsideWork(city.zone, meetingStart)
        table.insert(line, timeline.strip(city, render, meetingIndex, outside))
    end
    table.insert(line, ui.row({ width = CONTROLS_WIDTH, gap = 1, align = "center", justify = "end" },
        rowControls(city, index, report, imperial)))
    -- Forecast cells have independent tooltip targets. Only the clock row
    -- owns the hover highlight, so crossing those cells never repaints the card.
    local body = { ui.row({ key = "row:" .. city.id, align = "center", onHover = rowHover,
        radius = 6, fill = active and "surface_container_high" or nil }, line) }
    if expanded == city.id and options.weather ~= false and report and report.daily then
        local preview = timeline.comparing() and instant or nil
        table.insert(body, forecast(report, city.zone, preview, imperial, showTimeline,
            options.ranges ~= false, options.colored ~= false))
    end
    return ui.column({ key = "city" .. city.id, gap = 6, paddingH = 5, paddingV = 6,
        radius = 9, fill = "surface_container" }, body)
end

function view.hover(state, key)
    if not opened then return end
    local changed = trackRow(state, key:match("^(.*):%d+$"))
    if timeline.hover(state, key) or changed then render() end
    if timeline.pendingLeave() then panel.setNeedsFrameTick(true) end
end

function view.frame()
    if not opened then return end
    local now = noctalia.nowMs()
    local expired = timeline.expireHover(now)
    if leaveRowAt and now >= leaveRowAt then
        hovered, leaveRowAt, expired = nil, nil, true
    end
    if not picker.tick(now) and expired then render() end
    if not picker.pending() and not leaveRowAt and not timeline.pendingLeave() then panel.setNeedsFrameTick(false) end
end

local function toggleEdit()
    editing = not editing
    moving, expanded = nil, nil
    picker.close()
    render()
end

local function meetingBanner(cities)
    local pin = cities[1]
    local selected = timeline.selectedMeeting() == meetingStart
    local outside = {}
    for _, city in ipairs(cities) do
        if timeline.outsideWork(city.zone, meetingStart) then table.insert(outside, city.name) end
    end
    local hint = selected and tr("now") or tr("compareEvent")
    local parts = {
        ui.glyph({ name = selected and not showTimeline and "lock" or "calendar-time", color = "primary", size = 17 }),
        ui.label({ text = meeting.title, fontWeight = "bold", fontSize = 13, maxLines = 1, flexGrow = 1 }),
        caption(display.date(pin.zone, meetingStart) .. " · " .. display.clock(pin.zone, meetingStart), "primary"),
    }
    if #outside > 0 then
        table.insert(parts, ui.glyph({ name = "briefcase-off", size = 16, color = "secondary" }))
        table.insert(parts, caption(tostring(#outside), "secondary"))
        hint = hint .. "\n" .. tr("outsideWork", { cities = table.concat(outside, ", ") })
    end
    return ui.row({ align = "center", paddingH = 9, height = 33, radius = 7, gap = 6,
        tooltip = tr("next") .. " · " .. meeting.title .. " · " .. pin.name .. "\n" .. hint,
        fill = selected and "primary/0.15" or "surface_container_high",
        onClick = function()
            if selected then timeline.reset() else timeline.previewMeeting(meetingStart, pin.zone) end
            render()
        end }, parts)
end

render = function()
    if not opened then return end
    local cities = snapshot.cities or {}
    local pinned = cities[1]
    local imperial = noctalia.getSetting("weather.unit") == "imperial"
    local header = {
        ui.glyph({ name = "world", size = 22, color = "primary" }),
        ui.label({ text = tr("title"), fontSize = 18, fontWeight = "bold", flexGrow = 1 }),
    }
    if showTimeline and pinned then
        table.insert(header, icon("chevron-left", "previousDay", function() timeline.shift(-1); render() end))
        table.insert(header, icon("clock", "now", function() timeline.reset(); render() end))
        table.insert(header, icon("chevron-right", "nextDay", function() timeline.shift(1); render() end))
    end
    table.insert(header, icon("calendar", "calendar", openCalendar))
    table.insert(header, icon("plus", "add", function() addClock() end))
    table.insert(header, icon("x", "close", function() panel.close() end))
    local content = { ui.row({ align = "center", gap = 6 }, header) }
    if picker.active() then picker.controls(content, cities, render, send, showTimeline) end
    local now = os.time()
    local instant = pinned and timeline.instant(now, pinned.zone) or now
    local pinnedDate = pinned and display.date(pinned.zone, instant)
    local meetingIndex = pinned and timeline.meetingColumn(meetingStart)
    if pinned and meeting and not picker.active() then table.insert(content, meetingBanner(cities)) end
    if pinned and showTimeline then
        local shifted = timeline.comparing() and display.date(pinned.zone, now) ~= pinnedDate
        local stamp = {
            caption(display.date("UTC", instant) .. "  ·", shifted and "secondary" or nil),
            ui.label({ text = noctalia.formatTime("%H:%M", instant, "UTC") .. " UTC",
                fontSize = 13, fontWeight = "bold", color = "primary" }),
        }
        if timeline.isLocked() then
            table.insert(stamp, ui.glyph({ name = "lock", size = 14, color = "primary" }))
        end
        table.insert(content, ui.row({ align = "center", paddingH = SCROLL_INSET + 5 }, {
            ui.row({ width = GRIP_WIDTH + NAME_WIDTH + CLOCK_WIDTH, gap = 6, align = "center",
                tooltip = timeline.isLocked() and tr("held") or nil }, stamp),
            ui.row({ width = timeline.width, gap = 10, align = "center", tooltip = tr("preview") }, {
                caption(tr("hours")), ui.box({ height = 1, flexGrow = 1, fill = "outline_variant" }),
            }),
            ui.row({ width = CONTROLS_WIDTH, justify = "center" }, {
                caption(editing and tr("edit") or (options.weather ~= false and snapshot.hasWeather and tr("weather") or "")),
            }),
        }))
    end
    if snapshot.removed and dismissed ~= snapshot.removed.id and not picker.active() then
        local removed = snapshot.removed
        table.insert(content, ui.row({ gap = 4, align = "center", paddingH = 6, radius = 6, fill = "surface_container_high" }, {
            ui.label({ text = tr("removed", { city = removed.name }), fontSize = 13, flexGrow = 1, maxLines = 1 }),
            ui.button({ glyph = "arrow-back-up", text = tr("undo"), controlSize = "sm",
                onClick = function() send("undo") end }),
            icon("x", "close", function() dismissed = removed.id; render() end),
        }))
    end
    if pinned then
        table.insert(content, ui.column({ paddingH = SCROLL_INSET }, {
            cityCard(pinned, 1, instant, imperial, pinnedDate, meetingIndex),
        }))
        if #cities > 1 then
            local rows = {}
            for i = 2, #cities do
                if #cities > 2 then table.insert(rows, insertionSlot(i)) end
                table.insert(rows, cityCard(cities[i], i, instant, imperial, pinnedDate, meetingIndex))
            end
            if #cities > 2 then table.insert(rows, insertionSlot(#cities + 1)) end
            table.insert(content, ui.scroll({ key = "cities", flexGrow = 1, gap = 1,
                revealKey = expanded and expanded ~= pinned.id and "city" .. expanded or nil }, rows))
        end
        local footer = {}
        if showTimeline then table.insert(footer, timeline.legend()) end
        table.insert(footer, ui.spacer({ flexGrow = 1 }))
        if options.weather ~= false and snapshot.hasWeather then
            local status = "Open-Meteo"
            if snapshot.updated > 0 then status = status .. " · " .. display.clock(nil, snapshot.updated) end
            if snapshot.failure then status = status .. " · " .. tr(snapshot.failure) end
            if snapshot.busy then status = status .. " …" end
            table.insert(footer, caption(status))
            table.insert(footer, icon("refresh", "refresh", function() send("refresh") end))
        end
        table.insert(footer, icon(editing and "check" or "pencil", editing and "done" or "edit", toggleEdit, editing))
        table.insert(content, ui.row({ align = "center", gap = 6 }, footer))
    elseif not picker.active() then
        table.insert(content, ui.button({ text = tr("add"), glyph = "plus", onClick = function() addClock() end }))
    end
    panel.render(ui.column({ gap = 8, flexGrow = 1 }, content))
end

noctalia.state.watch("snapshot", function(value)
    local oldPin = snapshot.cities and snapshot.cities[1]
    local newPin = value.cities[1]
    if (oldPin and oldPin.id) ~= (newPin and newPin.id) then
        timeline.reset()
        moving, expanded = nil, nil
    end
    snapshot = value
    render()
end)

local lastMinute
local function refreshTime()
    local now = noctalia.nowMs()
    lastMinute = math.floor(now / 60000)
    local events = options.meetings ~= false and noctalia.getSetting("calendar.enabled") and noctalia.calendarEvents()
    meeting = display.nextMeeting(events, now)
    meetingStart = meeting and math.floor(meeting.startMs / 1000)
    if timeline.selectedMeeting() and timeline.selectedMeeting() ~= meetingStart then timeline.reset() end
    render()
end

noctalia.state.watch("panelOptions", function(value)
    options = value
    timeline.setWorkHours(options.workStart, options.workEnd)
    if opened then refreshTime() end
end)

function view.update()
    if opened and math.floor(noctalia.nowMs() / 60000) ~= lastMinute then refreshTime() end
end

function view.open(withTimeline)
    showTimeline = withTimeline
    opened = true
    timeline.setWorkHours(options.workStart or 9, options.workEnd or 17)
    refreshTime()
end

function view.close()
    panel.setNeedsFrameTick(false)
    opened, editing = false, false
    expanded, moving, meeting, meetingStart = nil, nil, nil, nil
    hovered, leaveRowAt = nil, nil
    timeline.reset()
    picker.close()
end

function view.configChanged()
    if opened then refreshTime() end
end

panel.setWantsSecondTicks(true)
return view
