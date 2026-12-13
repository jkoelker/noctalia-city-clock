local display = {}
local tr = noctalia.tr

function display.condition(code, day)
    if not code then return "cloud-off", "unavailable" end
    if code == 0 then return day == 0 and "moon" or "sun", "clear" end
    if code < 3 then return day == 0 and "haze-moon" or "cloud-sun", "partly" end
    if code == 3 then return "cloud", "overcast" end
    if code < 50 then return "mist", "fog" end
    if code == 56 or code == 57 then return "cloud-rain", "freezingDrizzle" end
    if code == 66 or code == 67 then return "cloud-rain", "freezingRain" end
    if code < 60 then return "cloud-rain", "drizzle" end
    if code >= 95 then return "cloud-storm", "storm" end
    if (code >= 71 and code <= 77) or code >= 85 then return "cloud-snow", "snow" end
    return "cloud-rain", "rain"
end

function display.temperature(celsius, imperial, short)
    if type(celsius) ~= "number" then return "—" end
    if imperial then celsius = celsius * 1.8 + 32 end
    return tostring(math.floor(celsius + 0.5)) .. (short and "°" or tr(imperial and "fahrenheit" or "celsius"))
end

-- All-day entries are dates, not instants to convert between time zones.
function display.nextMeeting(events, nowMs)
    local first
    for _, event in ipairs(events or {}) do
        if not event.allDay and event.startMs >= nowMs and (not first or event.startMs < first.startMs) then
            first = event
        end
    end
    return first
end

function display.clock(zone, instant)
    return noctalia.formatTime(noctalia.timeFormat(), instant, zone)
end

-- The system's strftime language can differ from Noctalia's selected language.
function display.dateParts(zone, instant)
    local stamp = noctalia.formatTime("%w%d%m", instant, zone)
    return {
        weekday = tr("weekday" .. stamp:sub(1, 1)),
        date = tr("monthDay", { day = tonumber(stamp:sub(2, 3)), month = tr("month" .. stamp:sub(4)) }),
    }
end

function display.date(zone, instant)
    return tr("date", display.dateParts(zone, instant))
end

return display
