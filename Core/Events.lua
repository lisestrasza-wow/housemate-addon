-- Housemate: is a vendor's event on right now?
-- Vendor notes ("Cataclysm Timewalking only", "Feast of Winter Veil only")
-- are matched to Blizzard's own calendar holidays. Read-only calendar reads.
--
-- Timewalking: the calendar title is always "Timewalking Dungeon Event"; the
-- expansion is only named in Blizzard's description ("...past dungeons from
-- the Dragonflight expansion", "...from Classic World of Warcraft"). We match
-- the expansion words in that description. A note we can't match never
-- produces an "active" claim.

local _, ns = ...
ns = ns or {}

local Events = { list = {} }
ns.Events = Events

-- Note keyword -> words that must appear in the event (title or description).
local TIMEWALKING = {
    Classic = { "Classic" },
    Outland = { "Burning Crusade", "Outland" },
    Northrend = { "Wrath of the Lich King", "Northrend" },
    Cataclysm = { "Cataclysm" },
    Pandaria = { "Mists of Pandaria", "Pandaria" },
    ["Mists of Pandaria"] = { "Mists of Pandaria", "Pandaria" },
    Draenor = { "Warlords of Draenor", "Draenor" },
    ["Warlords of Draenor"] = { "Warlords of Draenor", "Draenor" },
    Legion = { "Legion" },
    ["Battle for Azeroth"] = { "Battle for Azeroth" },
    Shadowlands = { "Shadowlands" },
    Dragonflight = { "Dragonflight" },
}
local HOLIDAYS = { "Feast of Winter Veil", "Hallow's End", "Brewfest", "Lunar Festival", "Love is in the Air",
    "Noblegarden", "Children's Week", "Midsummer Fire Festival", "Darkmoon Faire", "Pilgrim's Bounty", "Day of the Dead",
    "Pirates' Day" }

-- What a vendor note needs: { kind = "timewalking", words = {...}, label } or
-- { kind = "holiday", title } or nil (a place note like "Founder's Point only").
-- A vendor who comes with several holidays has them all in labels, and in the label.
function Events.Requirement(note)
    if type(note) ~= "string" then return nil end
    local tw = note:match("^(.-) Timewalking only")
    if tw and TIMEWALKING[tw] then return { kind = "timewalking", words = TIMEWALKING[tw], label = tw .. " Timewalking" } end
    local found = {}
    for _, h in ipairs(HOLIDAYS) do if note:find(h, 1, true) then found[#found + 1] = h end end
    if #found == 0 then return nil end
    table.sort(found)
    return { kind = "holiday", title = found[1], label = table.concat(found, ", "), labels = #found > 1 and found or nil }
end

local function matches(req, e)
    if req.kind == "holiday" then
        for _, title in ipairs(req.labels or { req.title }) do if e.title == title then return true end end
        return false
    end
    if e.title ~= "Timewalking Dungeon Event" then return false end
    for _, w in ipairs(req.words) do
        if (e.description or ""):find(w, 1, true) then return true end
    end
    return false
end

-- now = seconds (time()). events: { {title, description, startTime, endTime} } with
-- times in seconds. Returns { on = true, ends = t } | { on = false, next = t } |
-- { on = false } (known event, not in the calendar window) | nil (not an event note).
function Events.Status(note, now, events)
    local req = Events.Requirement(note)
    if not req then return nil end
    local soonest, label -- one of several holidays: the active one, else the next one
    for _, e in ipairs(events or Events.list) do
        if matches(req, e) then
            if e.startTime <= now and now < e.endTime then return { on = true, ends = e.endTime, label = req.labels and e.title or req.label } end
            if e.startTime > now and (not soonest or e.startTime < soonest) then soonest, label = e.startTime, req.labels and e.title or nil end
        end
    end
    return { on = false, next = soonest, label = label or req.label }
end

-- Event times are kept on the player's own clock. They can be shown on either
-- clock, with the names Blizzard's own clock uses: "Local time", "Realm time".
Events.shift = 0 -- realm clock minus yours, in seconds
function Events.UseRealmTime(set)
    local saved = ns.App and ns.App.saved
    if set ~= nil and saved then saved.realmTime = set and true or nil end
    return saved and saved.realmTime == true or false
end
function Events.ClockName() return Events.UseRealmTime() and "Realm time" or "Local time" end
function Events.FormatDay(t) -- only the day, where space is short
    if not t then return "" end
    if Events.UseRealmTime() then t = t + Events.shift end
    return (date("%b %d", t):gsub(" 0", " "))
end
function Events.FormatTime(t)
    if not t then return "" end
    if Events.UseRealmTime() then t = t + Events.shift end
    local military = GetCVarBool and GetCVarBool("timeMgrUseMilitaryTime")
    local clock = military and date("%H:%M", t) or (date("%I:%M %p", t):gsub("^0", ""))
    return (date("%b %d", t):gsub(" 0", " ")) .. ", " .. clock
end

-- The next moment an event starts or ends after `now`, or nil.
function Events.NextChange(now)
    local soonest
    for _, e in ipairs(Events.list) do
        for _, t in ipairs({ e.startTime, e.endTime }) do
            if t > now and (not soonest or t < soonest) then soonest = t end
        end
    end
    return soonest
end

---------------------------------------------------------------------------
-- Live: read Blizzard's calendar holidays for this month and the next two,
-- one month at a time. Calendar times are realm time, so they are moved to the
-- player's own clock before they're compared or shown.
---------------------------------------------------------------------------
local function toSeconds(ct)
    if not ct then return nil end
    return time({ year = ct.year, month = ct.month, day = ct.monthDay, hour = ct.hour or 0, min = ct.minute or 0 })
end

function Events.Read(onDone, attempt)
    if not (C_Calendar and C_DateAndTime) then return end
    attempt = attempt or 1
    if attempt == 1 then pcall(C_Calendar.OpenCalendar) end
    C_Timer.After(3, function()
        local now = C_DateAndTime.GetCurrentCalendarTime()
        if not now then return end
        -- the player has the calendar open, or a fight is on: don't touch it, try later
        if InCombatLockdown() or (CalendarFrame and CalendarFrame:IsShown()) then
            C_Timer.After(30, function() Events.Read(onDone, attempt) end)
            return
        end
        pcall(C_Calendar.SetAbsMonth, now.month, now.year)
        -- realm clock minus your clock, to the nearest quarter hour
        local shift = math.floor(((toSeconds(now) or time()) - time()) / 900 + 0.5) * 900
        Events.shift = shift
        local list, seen = {}, {}
        local function month(offset)
            local okM, info = pcall(C_Calendar.GetMonthInfo, offset)
            local days = okM and info and info.numDays or 31
            for day = 1, days do
                local okN, n = pcall(C_Calendar.GetNumDayEvents, offset, day)
                for i = 1, (okN and n or 0) do
                    local okE, e = pcall(C_Calendar.GetDayEvent, offset, day, i)
                    if okE and e and e.calendarType == "HOLIDAY" then
                        local s, f = toSeconds(e.startTime), toSeconds(e.endTime)
                        local key = (e.title or "") .. (s or 0)
                        if s and f and not seen[key] then
                            seen[key] = true
                            local okH, h = pcall(C_Calendar.GetHolidayInfo, offset, day, i)
                            list[#list + 1] = { title = e.title, description = okH and h and h.description or "", startTime = s - shift, endTime = f - shift }
                        end
                    end
                end
            end
            if offset < 2 then C_Timer.After(0, function() month(offset + 1) end); return end
            -- the calendar can still be empty right after login: ask again a few times
            if #list == 0 and attempt < 4 then Events.Read(onDone, attempt + 1); return end
            Events.list = list
            if onDone then onDone() end
        end
        month(0)
    end)
end

return Events
