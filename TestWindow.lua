-- Decor Appraisal (dev build): plain test window to check verdicts in game.
-- Not the real UI: plain text, so every value the data layer produces is
-- visible and can be compared with Blizzard's catalog.

local _, ns = ...
local TW = {}
ns.TestWindow = TW

local OK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
local NO = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t"
local LABEL = "|cffffd200%s:|r %s"
local SIZE = { [65] = "Tiny", [66] = "Small", [67] = "Medium", [68] = "Large", [69] = "Huge" }
local VERDICT_TEXT = {
    canGet = OK .. " You can buy this now",
    priceOkUnchecked = "Price covered (a requirement can't be checked)",
    short = NO .. " %s",
    priceUnknown = "Price can't be checked",
    noPrice = "Ways to get it",
    shop = "Shop",
    otherFaction = "%s only",
    none = "No source information",
    eventOnly = "|cff91c8f4Only during %s|r",
}

local frame, search, results, body, current

local function mark(status)
    if status == "met" then return " " .. OK elseif status == "short" then return " " .. NO end
    return ""
end

local function currencyText(id, amount)
    local c = C_CurrencyInfo.GetCurrencyInfo(id)
    if not c then return tostring(amount) end
    return string.format("%s |T%d:14|t %s", BreakUpLargeNumbers(amount), c.iconFileID or 0, c.name)
end

local function itemName(id)
    return ns.Theme.ItemName(id)
end

local function itemText(id, amount)
    local name = itemName(id) or "..."
    local icon = C_Item.GetItemIconByID(id)
    return string.format("%s |T%s:14|t %s", BreakUpLargeNumbers(amount), icon or 0, name)
end

local function costLine(c)
    local p = c.part
    local text
    if p.type == "money" then text = GetMoneyString(p.copper, true)
    elseif p.type == "currency" or c.currencyID then text = currencyText(c.currencyID or p.id, p.amount)
    elseif p.type == "item" then text = itemText(p.id, p.amount)
    else text = tostring(p.amount) .. " (currency not loaded yet)" end
    local have = ""
    if c.have ~= nil then
        have = p.type == "money" and ("  |cffaaaaaa(you have " .. GetMoneyString(c.have, true) .. ")|r")
            or ("  |cffaaaaaa(you have " .. BreakUpLargeNumbers(c.have) .. ")|r")
    end
    return LABEL:format("Cost", text) .. mark(c.status) .. have
end

local function reqLine(r)
    local label = ({ reputation = "Faction", renown = "Renown", achievement = "Achievement", quest = "Required Quest" })[r.kind] or r.kind
    local text = r.text or ""
    if r.standingText then text = text .. " - " .. r.standingText end
    local extra = ""
    if r.kind == "quest" and r.status ~= "met" and r.warbandDone then extra = "  |cff91c8f4(done on another character)|r" end
    return LABEL:format(label, text) .. mark(r.status) .. extra
end

-- Other characters for a short cost: who has it.
local function othersLines(c, lines)
    if not ns.App.characters then return end
    local kind, id
    if c.currencyID then kind, id = "currency", c.currencyID
    elseif c.part.type == "money" then kind = "money"
    elseif c.part.type == "item" then kind, id = "item", c.part.id end
    if not kind then return end
    local list = ns.App.characters:Others(kind, id)
    if not list or #list == 0 then return end
    for i = 1, math.min(3, #list) do
        local o = list[i]
        local v = kind == "money" and GetMoneyString(o.value, true) or BreakUpLargeNumbers(o.value)
        local when = o.live and "live" or (o.at and ("as of " .. date("%b %d %H:%M", o.at)) or "saved")
        lines[#lines + 1] = string.format("      |cffaaaaaa%s · %s · %s|r", o.name or "?", v, when)
    end
    if #list > 3 then lines[#lines + 1] = string.format("      |cffaaaaaaShow all (%d)|r", #list) end
end

local function offerBlock(e, selected, lines)
    local o = e.offer
    lines[#lines + 1] = selected and "|cff80dfa3> selected|r" or " "
    if o.kind == "shop" or o.kind == "promotion" then
        lines[#lines + 1] = o.kind == "shop" and "Shop" or "Promotion"
        return
    end
    for _, r in ipairs(e.requirements) do lines[#lines + 1] = reqLine(r) end
    local kindLabel = ({ vendor = "Vendor", quest = "Quest", achievement = "Achievement", profession = "Profession",
        drop = "Drop", treasure = "Treasure", gameMode = "Game Mode", item = "Item", activity = "Activity",
        gather = "Gather", building = "Building", creature = "Creature", job = "Job", event = "Event" })[o.kind] or o.kind
    local name = o.name or ""
    if o.faction and o.faction ~= UnitFactionGroup("player") then name = name .. "  |cffefa3a3(" .. o.faction .. " only)|r" end
    lines[#lines + 1] = LABEL:format(kindLabel, name)
    for _, d in ipairs(o.details or {}) do lines[#lines + 1] = LABEL:format(d.kind, d.name) end
    for _, z in ipairs(o.zones or {}) do
        local zf = o.zoneFaction and o.zoneFaction[z]
        local tag = (zf and not o.faction and zf ~= UnitFactionGroup("player")) and ("  |cffefa3a3(" .. zf .. " only)|r") or ""
        lines[#lines + 1] = LABEL:format("Zone", z) .. tag
    end
    if o.availability then
        local ev = e.event
        local when = ""
        if ev and ev.on then when = "  |cff80dfa3· on now, until " .. date("%b %d", ev.ends) .. "|r"
        elseif ev and ev.next then when = "  |cffaaaaaa· next: " .. date("%b %d", ev.next) .. "|r" end
        lines[#lines + 1] = "|cff91c8f4" .. o.availability .. "|r" .. when
    end
    if o.category then lines[#lines + 1] = LABEL:format("Category", o.category) end
    for _, c in ipairs(e.costs) do
        lines[#lines + 1] = costLine(c)
        if c.status == "short" then othersLines(c, lines) end
    end
    if o.priceHidden then lines[#lines + 1] = "|cffaaaaaaPrice hidden: " .. o.priceHidden .. "|r" end
    for _, n in ipairs(o.notes or {}) do lines[#lines + 1] = "|cffd8cec0" .. n .. "|r" end
end

local function render(entry)
    local info = entry.info
    local res = ns.App.Evaluate(entry)
    local lines = {}
    local q = info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
    lines[#lines + 1] = (q and q.hex or "|cffffffff") .. (info.name or "?") .. "|r"
    local owned = (info.totalNumStored or 0) + (info.remainingRedeemable or 0) + (info.totalNumPlaced or 0)
    lines[#lines + 1] = string.format("Owned %d · stored %d · placed %d", owned,
        (info.totalNumStored or 0) + (info.remainingRedeemable or 0), info.totalNumPlaced or 0)
    local meta = { SIZE[info.size] or "", "Placement cost " .. tostring(info.placementCost or "?") }
    if info.canCustomize then meta[#meta + 1] = "Dyeable" end
    if (info.firstAcquisitionBonus or 0) > 0 and owned == 0 then meta[#meta + 1] = "First-time bonus +" .. info.firstAcquisitionBonus end
    if info.isAllowedOutdoors == false then meta[#meta + 1] = "Indoors only" end
    if info.isUniqueTrophy then meta[#meta + 1] = "Unique trophy" end
    lines[#lines + 1] = "|cffaaaaaa" .. table.concat(meta, " · ") .. "|r"
    lines[#lines + 1] = " "
    if not res then
        lines[#lines + 1] = "Still loading..."
    else
        local v = VERDICT_TEXT[res.verdict] or res.verdict
        if res.verdict == "short" then
            local why = "You can't buy this yet"
            local b = res.best
            local onlyCost = b and #b.costs > 0
            if b then for _, r in ipairs(b.requirements) do if r.status == "short" then onlyCost = false end end end
            for _, r in ipairs(res.listedConditions or {}) do if r.status == "short" then onlyCost = false end end
            if onlyCost then
                for _, c in ipairs(b.costs) do
                    if c.status == "short" and c.part.type ~= "money" then
                        local name = c.currencyID and (C_CurrencyInfo.GetCurrencyInfo(c.currencyID) or {}).name
                            or (c.part.type == "item" and itemName(c.part.id)) or ""
                        why = string.format("Need %s more %s", BreakUpLargeNumbers(c.need - c.have), name)
                        break
                    elseif c.status == "short" then why = "Need " .. GetMoneyString(c.need - c.have, true) .. " more" break end
                end
            end
            v = v:format(why)
        elseif res.verdict == "eventOnly" then
            local ev = res.best and res.best.event
            v = v:format(ev and ev.label or "an event")
            if ev and ev.next then v = v .. "  |cffaaaaaa(next: " .. date("%b %d", ev.next) .. ")|r" end
        elseif res.verdict == "otherFaction" then
            v = v:format(res.best and res.best.offer.faction or "Other faction")
        end
        lines[#lines + 1] = "|cffffffff" .. v .. "|r"
        for _, r in ipairs(res.listedConditions or {}) do lines[#lines + 1] = reqLine(r) end
        for _, e in ipairs(res.offers) do offerBlock(e, e == res.best, lines) end
        lines[#lines + 1] = " "
        lines[#lines + 1] = string.format("|cff777777debug: recordID %d · verdict %s · %d offer(s)|r", entry.recordID, res.verdict, #res.offers)
    end
    body:SetText(table.concat(lines, "\n"))
    frame.Scroll:SetVerticalScroll(0)
end

local function build()
    frame = CreateFrame("Frame", "DecorAppraisalDevWindow", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(520, 600)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)
    local version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("DecorAppraisalDev", "Version")) or "?"
    frame.TitleText:SetText("Decor Appraisal · test window · v" .. version)
    tinsert(UISpecialFrames, "DecorAppraisalDevWindow") -- Escape closes it

    search = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    search:SetSize(300, 22)
    search:SetPoint("TOPLEFT", 16, -32)
    search:SetScript("OnTextChanged", function(self)
        SearchBoxTemplate_OnTextChanged(self)
        TW.Results(self:GetText())
    end)
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", search, "RIGHT", 10, 0)
    hint:SetText("or click an item in the catalog")

    results = {}
    for i = 1, 8 do
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(480, 16)
        b:SetPoint("TOPLEFT", 20, -58 - (i - 1) * 16)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetPoint("LEFT")
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b:SetScript("OnClick", function(self) if self.entry then TW.Show(self.entry) end end)
        b:Hide()
        results[i] = b
    end

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -194)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(460, 10)
    scroll:SetScrollChild(child)
    body = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOPLEFT")
    body:SetWidth(455)
    body:SetJustifyH("LEFT")
    body:SetSpacing(3)
    frame.Scroll = scroll
    hooksecurefunc(body, "SetText", function() child:SetHeight(math.max(10, body:GetStringHeight() + 10)) end)
end

function TW.Results(text)
    local list = ns.Catalog.Search(text, #results)
    for i, b in ipairs(results) do
        local e = list[i]
        b.entry = e
        if e then b.text:SetText(e.info.name); b:Show() else b:Hide() end
    end
end

function TW.Show(entry)
    if not frame then build() end
    current = entry
    frame:Show()
    render(entry)
end

function TW.Refresh() if frame and frame:IsShown() and current then render(current) end end
function TW.IsShown() return frame and frame:IsShown() end

function TW.Toggle(msg)
    if not frame then build() end
    if frame:IsShown() and (msg or "") == "" then frame:Hide(); return end
    frame:Show()
    if msg and msg ~= "" then search:SetText(msg) end
    search:SetFocus()
end
