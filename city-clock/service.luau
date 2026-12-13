local path = noctalia.pluginDataDir() .. "/cities.json"
local raw = noctalia.readFile(path)
local cities = raw and noctalia.json.decode(raw) or {}
-- The panel, bar tooltip and drop slots all use this same order.
local function pinFirst(list, index)
    if not list[1] then return end
    if index > 1 then
        table.insert(list, 1, table.remove(list, index))
    end
    for i, city in ipairs(list) do
        local pinned = i == 1 or nil
        if city.pinned ~= pinned then
            list[i] = table.clone(city)
            list[i].pinned = pinned
        end
    end
end

-- Clock-only entries have a zone but no coordinates. Only changes to the
-- set of weather locations require a new batch, not sorting or clock changes.
local function weatherLocations(list)
    local locations = {}
    for _, city in ipairs(list) do
        if city.lat then table.insert(locations, city) end
    end
    return locations
end

-- Existing lists can have a pin anywhere, or no explicit pin at all.
local initialPin = 1
for i, city in ipairs(cities) do
    if city.pinned then initialPin = i; break end
end
pinFirst(cities, initialPin)
local locations = weatherLocations(cities)
local weather = {}
local removed, beforeRemoval
local updated, due, generation = 0, 0, 0
local busy, failure = false, nil

local function publish()
    noctalia.state.set("snapshot", {
        cities = cities, weather = weather, hasWeather = #locations > 0, updated = updated,
        busy = busy, failure = failure, removed = removed,
    })
end

local function refresh()
    if busy then return end
    if #locations == 0 or noctalia.getSetting("shell.offline_mode") then
        failure = #locations > 0 and "offline" or nil
        if #locations == 0 then updated = 0 end
        publish()
        return
    end
    local lat, lon = {}, {}
    for i, city in ipairs(locations) do
        lat[i], lon[i] = tostring(city.lat), tostring(city.lon)
    end
    local url = "https://api.open-meteo.com/v1/forecast?latitude=" .. table.concat(lat, ",")
        .. "&longitude=" .. table.concat(lon, ",")
        .. "&timezone=auto&timeformat=unixtime&forecast_days=7"
        .. "&current=temperature_2m,weather_code,is_day,apparent_temperature,wind_speed_10m"
        .. "&daily=weather_code,temperature_2m_min,temperature_2m_max,precipitation_probability_max,sunrise,sunset"
        .. ",rain_sum,showers_sum,snowfall_sum"
        -- Include the left half of the strip even when it extends into yesterday.
        .. "&past_hours=14&forecast_hours=168"
        .. "&hourly=temperature_2m,apparent_temperature,weather_code,is_day,precipitation_probability,wind_speed_10m"
        .. ",rain,showers,snowfall"
    local request = generation
    local function complete(response)
        -- Open-Meteo returns an object for one point, an ordered array for several.
        if request ~= generation then return end
        local rows = response and response.ok and noctalia.json.decode(response.body)
        if rows and rows.current then rows = { rows } end
        local nextWeather = {}
        for i, city in ipairs(locations) do
            local row = rows and rows[i]
            if not row or not row.current or type(row.current.temperature_2m) ~= "number" then
                nextWeather = nil
                break
            end
            nextWeather[tostring(city.id)] = { current = row.current, daily = row.daily, hourly = row.hourly }
        end
        busy = false
        if nextWeather then
            weather, failure, updated = nextWeather, nil, os.time()
            due = updated + noctalia.getSetting("weather.refresh_minutes") * 60
        else
            failure, due = "unavailable", os.time() + 300
        end
        publish()
    end
    busy = true
    publish()
    if not noctalia.http({ url = url }, complete) then complete(nil) end
end

local function invalidate()
    generation = generation + 1
    busy = false
    refresh()
end

local function indexOf(id)
    for i, city in ipairs(cities) do
        if city.id == id then return i end
    end
end

local function edit(command)
    local action = command.action
    if action == "undo" then return beforeRemoval, removed end
    if action == "add" or action == "upgrade" then
        local entry = command.city
        if indexOf(entry.id) then return end
        local index = #cities + 1
        if action == "upgrade" then
            index = indexOf(command.slot)
            if not index or cities[index].lat or not entry.lat then return end
        end
        local nextCities = table.clone(cities)
        nextCities[index] = entry
        if index == 1 then pinFirst(nextCities, 1) end
        return nextCities, entry
    end

    local index = indexOf(command.id)
    if not index then return end
    local nextCities = table.clone(cities)
    if action == "remove" then
        local deleted = table.remove(nextCities, index)
        if deleted.pinned then pinFirst(nextCities, 1) end
        return nextCities, nil, deleted
    elseif action == "pin" and index > 1 then
        pinFirst(nextCities, index)
    elseif action == "move" and index > 1 then
        -- Drop slots refer to gaps in the original list, before we lift the row.
        local target = command.slot
        if target > index then target = target - 1 end
        if target == index or target < 2 or target > #cities then return end
        table.insert(nextCities, target, table.remove(nextCities, index))
    else
        return
    end
    return nextCities
end

noctalia.state.watch("command", function(command)
    if command.action == "refresh" then refresh(); return end
    local nextCities, added, deleted = edit(command)
    if not nextCities then return end
    local encoded = #nextCities == 0 and "[]" or noctalia.json.encode(nextCities)
    if not noctalia.writeFile(path, encoded) then
        noctalia.notify(noctalia.tr("appName"), noctalia.tr("saveError"))
        return
    end
    -- Edits copy the list and any changed pins, so the previous list is an exact undo.
    beforeRemoval = deleted and cities
    cities, removed = nextCities, deleted
    if (added and added.lat) or (deleted and deleted.lat) then
        locations = weatherLocations(cities)
        if deleted then weather[tostring(deleted.id)] = nil end
        if added or busy or #locations == 0 then
            invalidate()
            return
        end
    end
    publish()
end)

function update()
    if #locations > 0 and failure ~= "offline" and os.time() >= due then refresh() end
end

function onResume() update() end
function onConfigChanged() invalidate() end
function onIpc(event) if event == "refresh" then refresh() end end

noctalia.setUpdateInterval(60000)
refresh()
