-- Housemate: how to start a decor quest.
-- Who gives it, where, and which quest of its storyline is next for this character.
-- The facts are stored (Data/QuestStarts.lua); only what you've done is read live.
local _, ns = ...
local QuestStart = {}
ns.QuestStart = QuestStart

local function spotOf(s)
    if not s then return nil end
    local m, x, y = s:match("^(%d+)/(%d+)/(%d+)$")
    if m then return { map = tonumber(m), x = tonumber(x) / 10, y = tonumber(y) / 10 } end
    return s:match("^%d+$") and { map = tonumber(s) } or nil
end

local function has(list, id)
    for n in (list or ""):gmatch("%d+") do if tonumber(n) == id then return true end end
    return false
end

-- One stored step, read for one faction.
local function read(id, faction)
    local D = ns.QuestStarts
    local s = D and D.step[id]
    if not s then return nil end
    local gate = s:match(":(.+)$")
    local a, h = s:match("@([%d/]+)~?([%d/]*)")
    local g1, g2 = s:match("#([%w]+)/?([%w]*)")
    local horde = faction == "Horde"
    local giver = (horde and g2 ~= "" and g2) or g1
    return {
        id = id, spot = spotOf(horde and h ~= "" and h or a),
        giver = giver and D.giver[giver] or nil, how = D.how[id],
        leadTo = tonumber(s:match(">(%d+)")), group = s:match("&(%d+)"),
        faction = gate and ((gate:match("^A") and "Alliance") or (gate:match("^H") and "Horde")) or nil,
        races = gate and gate:match("r([%d%.]+)"), classes = gate and gate:match("c([%d%.]+)"),
        gone = gate == "X",
    }
end

function QuestStart.Title(id)
    local t = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
    if t and t ~= "" then return t end
    return ns.QuestStarts.title[id]
end

local function myRace() return UnitRace and select(3, UnitRace("player")) end
local function myClass() return UnitClass and select(3, UnitClass("player")) end

-- Can this character take the step? (races and classes only for the one you play)
local function fits(st, faction, isMe)
    if st.gone or (st.faction and st.faction ~= faction) then return false end
    if st.races and not (isMe and has(st.races, myRace())) then return false end
    if st.classes and not (isMe and has(st.classes, myClass())) then return false end
    return true
end

-- "Worgen" / "Druid": who a quest is for, when it's not for everyone.
local function onlyFor(st)
    local out = {}
    local races = {}
    for n in (st.races or ""):gmatch("%d+") do races[#races + 1] = tonumber(n) end
    if #races > 0 then out[1] = ns.RaceNames(races) end
    if #out == 0 then
        local names = {}
        for n in (st.classes or ""):gmatch("%d+") do
            local name = GetClassInfo and GetClassInfo(tonumber(n))
            if name then names[#names + 1] = name end
        end
        if #names <= 3 then out = names end -- "everyone but one class" isn't worth a line
    end
    return #out > 0 and table.concat(out, ", ") or nil
end

-- The race a quest is for, when it's one this character isn't ("Worgen"). nil when it can
-- take the quest, or when its race isn't known.
local gates = {} -- [questID] = "22" | "52.70" | false, read once
function QuestStart.OtherRace(ids, race)
    if not race then return nil end
    local found
    for _, id in ipairs(ids) do
        local g = gates[id]
        if g == nil then
            local st = read(id, "Alliance")
            g = st and (st.gone and "gone" or st.races) or false
            gates[id] = g
        end
        if g ~= "gone" then
            if not g or has(g, race) then return nil end
            found = found or g
        end
    end
    if not found then return nil end
    local list = {}
    for n in found:gmatch("%d+") do list[#list + 1] = tonumber(n) end
    local names = ns.RaceNames(list)
    return names ~= "" and names or nil
end

local function onQuest(id)
    return C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) or false
end

-- ids = the quest's IDs (one per faction or variant). done(id) -> true | false | nil.
-- Returns { quest, next, line, count, total, active, onlyFor, otherFaction } or nil.
function QuestStart.For(ids, faction, isMe, done)
    if not (ns.QuestStarts and ids) then return nil end
    local quest, other
    for _, id in ipairs(ids) do
        local st = read(id, faction)
        if st and not st.gone then
            if st.faction and st.faction ~= faction then other = other or st
            elseif not quest or (fits(st, faction, isMe) and not fits(quest, faction, isMe)) then quest = st end
        end
    end
    local out = {}
    if not quest then
        if not other then return nil end
        faction, isMe, done = other.faction, false, nil
        quest, out.otherFaction = read(other.id, faction), faction
    end
    out.quest, out.next = quest, quest
    out.onlyFor = onlyFor(quest)
    out.active = isMe and onQuest(quest.id) or false
    if out.active or out.otherFaction or (isMe and not fits(quest, faction, true)) then return out end
    local lineID = ns.QuestStarts.lineOf[quest.id]
    if type(lineID) == "table" then lineID = lineID[faction == "Horde" and "H" or "A"] end
    local line = lineID and ns.QuestStarts.line[lineID]
    if not line or not (isMe and done) then return out end
    -- the storyline up to this quest, for this character
    local steps, lastDone = {}, 0
    for n in line[2]:gmatch("%d+") do
        local id = tonumber(n)
        if id == quest.id then break end
        local st = read(id, faction)
        if st and fits(st, faction, true) then
            st.done = done(id) == true
            -- a lead-in drops out once you're on, or past, the quest it leads to
            if not (st.leadTo and not st.done and (done(st.leadTo) == true or onQuest(st.leadTo))) then
                steps[#steps + 1] = st
                if st.done then lastDone = #steps end
            end
        end
    end
    out.line, out.total, out.count = line[1], #steps + 1, 0
    for _, st in ipairs(steps) do if st.done then out.count = out.count + 1 end end
    -- next = the first one left after the latest you did (or beside it, in an any-order group)
    local from = lastDone + 1
    while from > 1 and lastDone > 0 and steps[from - 1] and steps[lastDone].group and steps[from - 1].group == steps[lastDone].group do from = from - 1 end
    for i = math.max(from, 1), #steps do
        if not steps[i].done then out.next = steps[i]; break end
    end
    out.active = onQuest(out.next.id)
    return out
end

-- The way to where a quest starts: the same steps as for a vendor.
function QuestStart.Directions(st, faction)
    if not (st and st.spot) then return nil end
    local info = C_Map.GetMapInfo(st.spot.map)
    local zone = info and info.name or ""
    local steps, spot = ns.Directions.Steps(st.spot, zone, st.giver or "the quest start", faction)
    return steps, spot, zone
end

return QuestStart
