local addonName, addon = ...
local L = addon.L
local UI = {}
addon.RollUI = UI

local function window(width, height, x, y)
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetPoint("CENTER", x, y)
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8" })
    f:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
    f:EnableMouse(true)
    f:Hide()
    return f
end

local function label(f, y)
    local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOP", 0, y)
    text:SetWidth(f:GetWidth() - 12)
    return text
end

local function button(f, title, x, y, width, click)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("TOP", x, y)
    b:SetText(title)
    b:SetScript("OnClick", click)
    return b
end

local roll = window(318, 92, 0, 170)
roll:SetBackdropColor(0, 0, 0, 0)

local backing = roll:CreateTexture(nil, "BACKGROUND")
backing:SetPoint("TOPLEFT", -3, -5)
backing:SetPoint("BOTTOMRIGHT", 8, -9)
backing:SetColorTexture(0.30, 0.19, 0.09, 1)

-- Raise the backing only under the straight trim, past the rooster's head.
local upperBacking = roll:CreateTexture(nil, "BACKGROUND")
upperBacking:SetPoint("TOPLEFT", 90, 8)
upperBacking:SetPoint("BOTTOMRIGHT", roll, "TOPRIGHT", 8, -5)
upperBacking:SetColorTexture(0.30, 0.19, 0.09, 1)

local beakBacking = roll:CreateTexture(nil, "BACKGROUND")
beakBacking:SetPoint("TOPLEFT", 81, 2)
beakBacking:SetSize(10, 7)
beakBacking:SetColorTexture(0.30, 0.19, 0.09, 1)

local assets = "Interface\\AddOns\\" .. addonName .. "\\Assets\\"
local featherFrame = assets .. "RollRoosterFrame.tga"

local function featherTrim(x, y, width, height, left, right, top, bottom)
    local trim = roll:CreateTexture(nil, "ARTWORK")
    trim:SetPoint("TOPLEFT", x, y)
    trim:SetSize(width, height)
    trim:SetTexture(featherFrame)
    trim:SetTexCoord(left, right, top, bottom)

    local warmHighlight = roll:CreateTexture(nil, "ARTWORK", nil, 1)
    warmHighlight:SetAllPoints(trim)
    warmHighlight:SetTexture(featherFrame)
    warmHighlight:SetTexCoord(left, right, top, bottom)
    warmHighlight:SetBlendMode("ADD")
    warmHighlight:SetVertexColor(0.24, 0.15, 0.05, 0.8)
end

featherTrim(42.1, 26, 292.9, 132, 0.15, 1, 0, 1)
-- Mirror the rounded right corner to keep the cropped left ornament out of the seam.
featherTrim(-11, -89, 53.1, 17, 1, 0.86, 0.8712, 1)

local ornament = roll:CreateTexture(nil, "OVERLAY")
ornament:SetSize(126, 118)
ornament:SetPoint("TOPLEFT", -11, 24)
ornament:SetTexture(assets .. "RollRoosterCorner.tga")

local icon = CreateFrame("Frame", nil, roll, "BackdropTemplate")
icon:SetPoint("TOPLEFT", 14, -14)
icon:SetSize(48, 48)
icon:SetBackdrop({
    bgFile = "Interface/Buttons/WHITE8X8",
    edgeFile = "Interface/Buttons/WHITE8X8",
    edgeSize = 2,
})
icon:SetBackdropColor(0.15, 0.09, 0.04, 1)
icon:SetBackdropBorderColor(0.67, 0.43, 0.20, 1)
icon:EnableMouse(true)
local texture = icon:CreateTexture(nil, "ARTWORK")
texture:SetPoint("TOPLEFT", 4, -4)
texture:SetPoint("BOTTOMRIGHT", -4, 4)

local titlePlate = roll:CreateTexture(nil, "BORDER")
titlePlate:SetPoint("TOPLEFT", 68, -14)
titlePlate:SetSize(202, 48)
titlePlate:SetColorTexture(0.18, 0.10, 0.045, 1)

local item = roll:CreateFontString(nil, "OVERLAY", "GameFontNormal")
item:SetPoint("LEFT", roll, "TOPLEFT", 78, -38)
item:SetSize(158, 42)
item:SetJustifyH("LEFT")

local timer = CreateFrame("StatusBar", nil, roll)
timer:SetPoint("TOPLEFT", 14, -70)
timer:SetSize(256, 12)
timer:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
timer:SetStatusBarColor(0.80, 0.57, 0.26)
local timerBackground = timer:CreateTexture(nil, "BACKGROUND")
timerBackground:SetAllPoints()
timerBackground:SetColorTexture(0.17, 0.09, 0.04, 1)
local clock = timer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
clock:SetPoint("CENTER")

local choices = {}
local current
local queue = {}
local cycle

local function updateTime(left)
    timer:SetValue(left)
    clock:SetText(left .. " s")
end

local function showNext()
    GameTooltip:Hide()
    repeat
        current = table.remove(queue, 1)
    until not current or current.deadline > GetServerTime()
    if cycle then cycle:SetShown(#queue > 0) end
    if not current then roll:Hide(); return end
    item:SetText(current.label or current.link)
    local _, _, _, _, itemIcon = C_Item.GetItemInfoInstant(current.link)
    texture:SetTexture(itemIcon or "Interface/Icons/INV_Misc_QuestionMark")
    timer:SetMinMaxValues(0, current.duration)
    updateTime(current.deadline - GetServerTime())
    for kind, b in pairs(choices) do
        b:SetEnabled(not current.choice and (current.kind == "any" or current.kind == kind or kind == "pass"))
    end
    roll:Show()
end

cycle = button(roll, ">", 55, -26, 24, function()
    table.insert(queue, current)
    showNext()
end)

local choiceIcons = {
    need = "Interface/Buttons/UI-GroupLoot-Dice-Up",
    greed = "Interface/Buttons/UI-GroupLoot-Coin-Up",
    pass = "Interface/Buttons/UI-GroupLoot-Pass-Up",
}

for i, kind in ipairs({ "need", "greed", "pass" }) do
    local choice = CreateFrame("Button", nil, roll)
    choice:SetPoint("RIGHT", -16, (2 - i) * 27)
    choice:SetSize(24, 24)
    choice:SetNormalTexture(choiceIcons[kind])
    choice:SetDisabledTexture(choiceIcons[kind])
    choice:SetHighlightTexture(choiceIcons[kind], "ADD")
    local iconOffsetY = kind == "greed" and -1 or 0
    for _, art in ipairs({ choice:GetNormalTexture(), choice:GetDisabledTexture(), choice:GetHighlightTexture() }) do
        art:ClearAllPoints()
        art:SetPoint("CENTER", choice, "CENTER", 0, iconOffsetY)
        art:SetSize(21, 21)
    end
    choice:GetDisabledTexture():SetDesaturated(true)
    choice:GetDisabledTexture():SetAlpha(0.45)
    choice:GetHighlightTexture():SetAlpha(0.25)
    choice:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L[kind])
        GameTooltip:Show()
    end)
    choice:SetScript("OnLeave", function() GameTooltip:Hide() end)
    choice:SetScript("OnClick", function()
        local request = current
        if not request or request.choice or GetServerTime() >= request.deadline then return end
        request.choice = kind
        for _, b in pairs(choices) do b:Disable() end
        request.vote(kind)
        C_Timer.After(2, function()
            if not request.closed and GetServerTime() < request.deadline then request.vote(kind) end
        end)
    end)
    choices[kind] = choice
end
icon:SetScript("OnEnter", function()
    if current then
        GameTooltip:SetOwner(icon, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(current.link)
        GameTooltip:Show()
    end
end)
icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
roll:SetScript("OnHide", function() GameTooltip:Hide() end)
roll:SetScript("OnUpdate", function()
    local left = current.deadline - GetServerTime()
    if left <= 0 then showNext() else updateTime(left) end
end)

function UI.open(request)
    request.duration = math.max(1, request.deadline - GetServerTime())
    table.insert(queue, request)
    if not current then showNext() else cycle:Show() end
end

function UI.close(id)
    for i = #queue, 1, -1 do
        if queue[i].id == id then queue[i].closed = true; table.remove(queue, i) end
    end
    if current and current.id == id then current.closed = true; showNext() end
    cycle:SetShown(#queue > 0)
end

function UI.reset()
    if current then current.closed = true end
    for _, request in ipairs(queue) do request.closed = true end
    queue = {}
    showNext()
end

local panel = window(540, 364, 0, -85)
local title, detail, note = label(panel, -48), label(panel, -76), label(panel, -190)
local page, index, selected, armed, member = "loot", 1
local controls, tabs = {}, {}
local refresh

local function navigate(target, n)
    page, index, armed, member = target, n, nil, nil
    refresh()
end

local function control(key, x, y, width, fn)
    controls[key] = button(panel, L[key], x, y, width, function()
        fn(addon.Raid, selected)
        refresh()
    end)
end

local function finish(raid, loot, delivered)
    if armed and armed.loot == loot and armed.delivered == delivered and armed.untilTime > GetServerTime() then
        if not raid.finish(loot, delivered) then print(L.unavailable) end
        armed = nil
    else
        armed = { loot = loot, delivered = delivered, untilTime = GetServerTime() + 8 }
    end
end

control("start", -172, -226, 172, function(r) r.toggle() end)
control("calculate", 4, -226, 166, function(r, loot)
    if r.isLead() then r.allocate() else r.action(loot, "allocate") end
end)
control("retry", 176, -226, 158, function(r, loot) r.action(loot, "retry") end)
control("confirm", 0, -262, 170, function(r, loot) r.action(loot, "confirm") end)
control("trade", -149, -262, 220, function(r, loot)
    if not r.trade(loot) then print(L.unavailable) end
end)
control("done", 40, -262, 148, function(r, loot) finish(r, loot, true) end)
control("cancel", 190, -262, 138, function(r, loot) finish(r, loot, false) end)
control("assign", 0, -262, 150, function(r, category) r.delegate(category, member) end)
control("sync", -172, -226, 172, function(r) r.sync() end)
control("allow", -110, -262, 200, function(r, guid) r.review(guid) end)
control("dismiss", 110, -262, 200, function(r, guid)
    if armed and armed.guid == guid and armed.untilTime > GetServerTime() then
        r.dismiss(guid)
        armed = nil
    else
        armed = { guid = guid, untilTime = GetServerTime() + 8 }
    end
end)
local choose = button(panel, "", 0, -140, 280, function()
    local names = addon.Raid.members()
    local nextIndex = 1
    for i, name in ipairs(names) do if name == member then nextIndex = i + 1 end end
    member = names[nextIndex]
    refresh()
end)

for i, key in ipairs({ "loot", "log", "admin", "check" }) do
    tabs[key] = button(panel, L[key], -202 + (i-1)*122, -10, 118, function()
        navigate(key, 1)
    end)
end

local resultPage = 1
local function showResults(text)
    local lines, line = {}, ""
    for entry in text:gmatch("[^,]+") do
        if #line + #entry > 65 then table.insert(lines, line); line = "" end
        line = line .. entry .. "  "
    end
    table.insert(lines, line)
    local pages = math.ceil(#lines / 4)
    if resultPage > pages then resultPage = 1 end
    local first = (resultPage - 1) * 4 + 1
    return table.concat(lines, "\n", first, math.min(first + 3, #lines)), pages
end
local more = button(panel, "", 170, -315, 145, function()
    resultPage = resultPage + 1
    refresh()
end)

refresh = function()
    local r = addon.Raid
    local lead = r.isLead()
    local localOwner = not IsInRaid() and r.session and r.session.leadGUID == UnitGUID("player")
    local s = (lead or localOwner) and r.session
    if not lead and page ~= "log" then page = "loot" end
    local pending = {}
    if lead and r.bags then
        for guid in pairs(r.bags.pending) do table.insert(pending, guid) end
        table.sort(pending)
    end
    for key, tab in pairs(tabs) do tab:SetShown(lead or key == "loot" or key == "log"); tab:SetEnabled(page ~= key) end
    tabs.check:SetText(L.check .. " (" .. #pending .. ")")
    for _, b in pairs(controls) do b:Hide() end
    choose:Hide()
    more:Hide()
    note:SetText("")
    detail:SetText(L.empty)
    local history = addon.db.history or {}
    local total = page == "admin" and #r.categories or page == "log" and #history
        or page == "check" and #pending or (lead or localOwner) and (s and s.nextLootId or 0) or #r.remote
    index = math.max(1, math.min(total, index))
    title:SetText("KomparaLoot  •  " .. L[page] .. "  " .. math.min(index, total) .. "/" .. total)
    if page == "admin" then
        selected = r.categories[index]
        local manager = s and s.delegates[selected]
        detail:SetText(L[selected] .. "\n\n" .. L.manager .. " — " .. (r.roster[manager] or (manager and L.absent or L.leader)))
        choose:SetText((member or L.leader) .. "  >")
        choose:Show()
        controls.assign:SetShown(s and not r.ended or false)
    elseif page == "check" then
        selected = pending[index]
        if selected then
            local copy = addon.Bags.find(selected)
            local location = copy and L.location:format(copy.bag, copy.slot) or L.missing
            detail:SetText(r.bags.pending[selected] .. "\n" .. selected .. " — " .. location .. "\n\n" .. L.warning)
            controls.allow:SetShown(not r.ended and addon.Bags.equipment(copy) == true)
            controls.dismiss:SetShown(not r.ended)
            if armed and armed.guid == selected and armed.untilTime > GetServerTime() then
                note:SetText(L.ignoreAgain)
            end
        end
    elseif page == "log" then
        local h = history[total - index + 1]
        if h then
            detail:SetText(date("%Y-%m-%d %H:%M", h.time) .. "\n\n" .. h.itemLink .. "\n" ..
                h.name .. " — " .. L[h.kind] .. " " .. h.score)
        end
    else
        selected = s and s.lootsById[s.id .. "-" .. index] or (not lead and not localOwner and r.remote[index])
        local loot = selected
        controls.start:SetShown(lead)
        controls.sync:SetShown(not lead and IsInRaid())
        controls.start:SetText(s and not r.ended and L.stop or L.start)
        controls.calculate:SetShown((lead and s and not r.ended and s:canAllocate()) or (loot and loot.ready) or false)
        if not loot then return end
        local w = loot.winner
        local results, pages = showResults(loot.results or r.results(loot))
        more:SetShown(pages > 1)
        more:SetText(L.results .. " " .. resultPage .. "/" .. pages .. " >")
        detail:SetText(loot.itemLink .. " — " .. L[loot.category] .. "\n" .. L[loot.status] ..
            (w and (" — " .. w.name .. " (" .. L[w.kind] .. " " .. w.score .. ")") or "") .. "\n\n" .. results)
        controls.retry:SetShown(not localOwner and loot.status == "no_winner" and (not lead or not r.ended))
        controls.confirm:SetShown(not localOwner and loot.status == "proposed")
        if (lead or localOwner) and loot.status == "pending_delivery" then
            controls.trade:SetText(L.trade .. w.name)
            controls.trade:SetShown(lead and w.guid ~= UnitGUID("player"))
            controls.done:Show()
            controls.cancel:Show()
            if armed and armed.loot == loot and armed.untilTime > GetServerTime() then
                note:SetText(armed.delivered and L.verify or L.sure)
            elseif lead and loot.authorized and w.guid ~= UnitGUID("player") then
                local copy = addon.Bags.find(loot.itemGUID)
                if copy and not addon.Bags.tradeable(copy) then
                    note:SetText(L.manualTrade .. " " .. L.location:format(copy.bag, copy.slot))
                end
            end
        end
    end
end
button(panel, "<", -55, -315, 52, function() resultPage = 1; navigate(page, index - 1) end)
button(panel, ">", 55, -315, 52, function() resultPage = 1; navigate(page, index + 1) end)
button(panel, "X", 242, -10, 26, function() panel:Hide() end)
panel:SetScript("OnHide", function() armed = nil end)
function UI.refresh() if panel:IsShown() then refresh() end end
SLASH_KOMPARALOOT1 = "/komparaloot"
SlashCmdList.KOMPARALOOT = function() panel:SetShown(not panel:IsShown()); UI.refresh() end
