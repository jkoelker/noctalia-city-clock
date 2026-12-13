-- Use the installed tzdata index for suggestions. The shell validates each zone.
local names
local function loadNames()
    names = {}
    local index = noctalia.readFile("/usr/share/zoneinfo/tzdata.zi") or ""
    for line in index:gmatch("[^\n]+") do
        local zone = line:match("^Z (%S+)") or line:match("^L %S+ (%S+)")
        if zone and zone ~= "Etc/UTC" then table.insert(names, zone) end
    end
    table.sort(names)
end

local function clock(zone)
    local name = zone:match("[^/]+$"):gsub("_", " ")
    return { id = zone, name = name, zone = zone }
end

return function(query)
    local text = noctalia.string.trim(query):gsub(" ", "_")
    local needle = text:lower()
    if needle == "" or needle == "utc" or needle == "etc/utc" then return { clock("UTC") } end
    if noctalia.isValidTimezone(text) then return { clock(text) } end
    if not names then loadNames() end
    local matches = {}
    for _, zone in ipairs(names) do
        local lower = zone:lower()
        if lower:find(needle, 1, true) and (#matches < 5 or lower == needle) and noctalia.isValidTimezone(zone) then
            if lower == needle then return { clock(zone) } end
            table.insert(matches, clock(zone))
        end
    end
    return matches
end
