local display = require("./display.luau")
local findZones = require("./zones.luau")
local tr = noctalia.tr
local picker = {}
local SEARCH_DELAY_MS = 250
local state
local request = 0

local function setQuery(value)
    -- A response for the previous text is already stale during the debounce.
    request = request + 1
    state.query, state.searchAt = value, nil
    if state.clockOnly then
        state.zones = findZones(value)
        state.message = #state.zones == 0 and "noZones" or nil
        return
    end
    state.term = noctalia.string.trim(value)
    if utf8.len(state.term) < 2 then
        state.places = {}
        state.message = "searchMinimum"
        return
    end
    state.message = "searching"
    state.searchAt = noctalia.nowMs() + SEARCH_DELAY_MS
    panel.setNeedsFrameTick(true)
end

local function setMode(clockOnly)
    state.clockOnly = clockOnly
    setQuery(state.query)
    -- Native inputs only read their initial value and focus when created.
    state.inputKey = "picker" .. request
end

function picker.open(clock)
    local query = clock and clock.zone ~= "UTC" and clock.name or ""
    state = { target = clock, query = query, places = {} }
    setMode(false)
end

function picker.close()
    request = request + 1
    state = nil
end

function picker.active()
    return state ~= nil
end

function picker.pending()
    return state ~= nil and state.searchAt ~= nil
end

local function canSearch()
    return picker.pending() or (state.message ~= "searchMinimum" and state.message ~= "searching")
end

local function search()
    state.searchAt = nil
    if noctalia.getSetting("shell.offline_mode") then state.message = "offline"; state.render(); return end
    request = request + 1
    local token = request
    local url = "https://geocoding-api.open-meteo.com/v1/search?count=6&language="
        .. tr("language") .. "&name=" .. noctalia.string.urlEncode(state.term)
    state.message = "searching"
    state.render()
    local function complete(response)
        if token ~= request then return end
        local data = response and response.ok and noctalia.json.decode(response.body)
        if data then
            state.places = {}
            for _, place in ipairs(data.results or {}) do
                if place.timezone and noctalia.isValidTimezone(place.timezone) then
                    table.insert(state.places, place)
                end
            end
            state.message = #state.places == 0 and "noResults" or nil
        else
            state.message = "searchError"
        end
        state.render()
    end
    if not noctalia.http({ url = url }, complete) then complete(nil) end
end

function picker.tick(nowMs)
    if not picker.pending() or nowMs < state.searchAt then return false end
    search()
    return true
end

local function saved(cities, id)
    for _, city in ipairs(cities) do
        if city.id == id then return true end
    end
    return false
end

local function modeButton(clockOnly, render)
    return ui.button({ glyph = clockOnly and "clock" or "cloud-sun", text = tr(clockOnly and "clockOnly" or "cityWeather"),
        selected = state.clockOnly == clockOnly, flexGrow = 1, controlSize = "sm", onClick = function()
            if state.clockOnly == clockOnly then return end
            setMode(clockOnly)
            render()
        end })
end

local function placeName(place, wide)
    if place.zone then return place.zone end
    local region = place.admin1 and place.admin1 .. ", " or ""
    return place.name .. " · " .. region .. ((wide and place.country) or place.country_code or place.timezone)
end

function picker.controls(content, cities, render, send, wide)
    state.render = render
    local token = request
    local function choose(place)
        if token ~= request or state.message or saved(cities, place.id) then return end
        local target = state.target
        local entry = place
        if not state.clockOnly then
            entry = { id = place.id, name = place.name, zone = place.timezone,
                lat = place.latitude, lon = place.longitude }
        end
        picker.close()
        if target then send("upgrade", entry, target.id) else send("add", entry) end
        render()
    end
    local function submit()
        if state.clockOnly then
            if #state.zones == 1 then choose(state.zones[1]) end
        elseif canSearch() then
            search()
        end
    end
    if state.target then
        table.insert(content, ui.label({ text = tr("upgradePrompt", { clock = state.target.zone }), fontSize = 14 }))
    else
        table.insert(content, ui.row({ gap = 6 }, { modeButton(false, render), modeButton(true, render) }))
    end
    local controls = {
        ui.input({ key = state.inputKey, value = state.query, flexGrow = 1, focus = true,
            placeholder = tr(state.clockOnly and "zoneSearch" or "search"), onSubmit = submit,
            onChange = function(value)
                local waiting = picker.pending()
                setQuery(value)
                if not waiting or not picker.pending() then render() end
            end }),
    }
    if not state.clockOnly then
        table.insert(controls, ui.button({ glyph = "search", tooltip = tr("search"), variant = "ghost",
            controlSize = "sm", enabled = canSearch(), onClick = submit }))
    end
    table.insert(controls, ui.button({ glyph = "x", tooltip = tr("cancel"), variant = "ghost",
        controlSize = "sm", onClick = function() picker.close(); render() end }))
    table.insert(content, ui.row({ gap = 6, align = "center" }, controls))

    -- Keep the previous matches in place, but only the current response is selectable.
    local now = os.time()
    for _, place in ipairs(state.clockOnly and state.zones or state.places) do
        local duplicate = saved(cities, place.id)
        local enabled = not duplicate and not state.message
        local zone = place.zone or place.timezone
        local name = placeName(place, wide)
        table.insert(content, ui.button({ key = "place" .. place.id, contentAlign = "start", controlSize = "sm",
            text = display.clock(zone, now) .. "  ·  " .. name, tooltip = place.zone or name .. " · " .. zone,
            glyph = duplicate and "check" or state.target and "cloud-sun" or "plus", enabled = enabled,
            onClick = enabled and function() choose(place) end or nil }))
    end
    if state.message then
        table.insert(content, ui.label({ text = tr(state.message), fontSize = 12, color = "on_surface_variant" }))
    end
end

return picker
