-- Housemate: errors and problem reports.
-- Addons can't send anything over the internet, so every report is text the
-- player copies and pastes into a GitHub issue themselves.
--   * Errors: our own code only, kept in saved data (last 20). Each error is
--     still passed on to the game's error handler, so BugSack and friends see it.
--   * Problem reports: what we know about one item, ready to paste.
-- No character names go into a report.

local ADDON_NAME, ns = ...
local ErrorLog = {}
ns.ErrorLog = ErrorLog

local MAX = 20
local pending = {} -- errors before saved data is ready
local told = false

local ADDON = ADDON_NAME

local function store()
    local saved = ns.App and ns.App.saved
    if not saved then return pending end
    saved.errors = saved.errors or {}
    for _, e in ipairs(pending) do saved.errors[#saved.errors + 1] = e end
    pending = {}
    while #saved.errors > MAX do table.remove(saved.errors, 1) end
    return saved.errors
end

function ErrorLog.Add(where, msg, stack)
    local _, build = GetBuildInfo()
    local list = store()
    -- the same error again just counts up
    for _, e in ipairs(list) do
        if e.msg == msg and e.where == where then e.n = (e.n or 1) + 1; e.t = time(); return end
    end
    list[#list + 1] = {
        t = time(), where = where, msg = tostring(msg), n = 1,
        stack = stack and stack:sub(1, 1200) or nil,
        ver = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "?", build = build,
    }
    while #list > MAX do table.remove(list, 1) end
    if not told then
        told = true
        print("|cff9488e6Housemate|r hit an error. Type |cffffffff/hmate bugs|r to copy it for a GitHub issue.")
    end
end

-- Wrap tbl[key] so an error in it is logged, then handed to the game as usual.
function ErrorLog.Guard(tbl, key, where)
    local fn = tbl and tbl[key]
    if type(fn) ~= "function" then return end
    tbl[key] = function(...)
        local n, args = select("#", ...), { ... }
        local results
        local ok = xpcall(function() results = { fn(unpack(args, 1, n)) } end, function(err)
            ErrorLog.Add(where or key, err, debugstack and debugstack(2) or nil)
            local handler = geterrorhandler and geterrorhandler()
            if handler then pcall(handler, err) end
            return err
        end)
        if ok and results then return unpack(results) end
    end
end

-- The error log as text.
function ErrorLog.Text()
    local list = store()
    local _, build, _, toc = GetBuildInfo()
    local lines = {
        "Housemate " .. (C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "?") .. " · WoW " .. (GetBuildInfo()) .. " (" .. tostring(build) .. ", " .. tostring(toc) .. ") · " .. (GetLocale and GetLocale() or ""),
        "",
    }
    if #list == 0 then lines[#lines + 1] = "No errors logged." end
    for i = #list, 1, -1 do
        local e = list[i]
        lines[#lines + 1] = string.format("[%s] %s ×%d (%s)", date("%Y-%m-%d %H:%M", e.t), e.where or "?", e.n or 1, e.ver or "?")
        lines[#lines + 1] = e.msg
        if e.stack then lines[#lines + 1] = e.stack end
        lines[#lines + 1] = ""
    end
    return table.concat(lines, "\n")
end

function ErrorLog.Clear()
    local saved = ns.App and ns.App.saved
    if saved then saved.errors = {} end
    pending = {}
end

-- Everything we know about one item, for a "wrong answer" report.
function ErrorLog.ItemReport(entry)
    local info = entry and entry.info or {}
    local lines = {
        "Housemate " .. (C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "?") .. " · WoW " .. (GetBuildInfo()) .. " · " .. (UnitFactionGroup("player") or "?") .. " · " .. (GetLocale and GetLocale() or ""),
        "Item: " .. (info.name or "?") .. " (record " .. tostring(entry and entry.recordID) .. ", item " .. tostring(info.itemID) .. ")",
        "",
        "Blizzard source text:",
        (info.sourceText or "(none)"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", "\n"),
        "",
    }
    local res = entry and ns.App.Result(entry)
    if res then
        for _, en in ipairs(ns.Endeavor.All()) do
            lines[#lines + 1] = "Neighborhood endeavor: " .. en.title .. " (" .. tostring(en.id) .. (en.zone and ", " .. en.zone or "") .. ")"
        end
        lines[#lines + 1] = "Housemate says: " .. tostring(res.verdict) .. " · status " .. tostring(ns.Browser.Bucket(entry))
        for _, e in ipairs(res.offers or {}) do
            local o = e.offer
            lines[#lines + 1] = string.format("- %s: %s%s · %s%s", o.kind or "?", o.name or "", (o.zones and o.zones[1]) and (", " .. o.zones[1]) or "",
                e.status and tostring(e.status) or "no price", e.otherFaction and " · other faction" or "")
            for _, r in ipairs(e.requirements or {}) do
                lines[#lines + 1] = string.format("    needs %s %s%s → %s%s", r.kind or "?", r.text or "", r.standingText and (" " .. r.standingText) or "",
                    tostring(r.status), r.ids and (" (ids " .. table.concat(r.ids, ",") .. ")") or "")
            end
            for _, c in ipairs(e.costs or {}) do
                local amount = (c.part and c.part.type == "money" and c.need and ns.Theme.Gold) and ns.Theme.Gold(c.need) or tostring(c.need or "?")
                local what = (c.part and c.part.type ~= "money") and (" " .. tostring(c.part.name or c.part.type)) or ""
                lines[#lines + 1] = string.format("    costs %s%s → %s", amount, what, tostring(c.status))
            end
        end
    end
    -- icons are pictures only in game: coins become letters, the rest go
    return (table.concat(lines, "\n"):gsub("|T(.-)|t", function(t)
        t = t:lower()
        return (t:find("goldicon") and "g") or (t:find("silvericon") and "s") or (t:find("coppericon") and "c") or ""
    end))
end
