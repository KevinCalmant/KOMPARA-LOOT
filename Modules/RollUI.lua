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

local panel = window(420, 190, 0, -50)
local title = label(panel, -10)
local detail = label(panel, -43)
local index = 1
local actions = {}
local function refresh()
    local raid = addon.Raid
    local s = raid.session
    local total = s and s.nextLootId or 0
    index = math.max(1, math.min(total, index))
    local loot = s and s.lootsById[s.id .. "-" .. index]
    local pending = 0
    if raid.bags then for _ in pairs(raid.bags.pending) do pending = pending + 1 end end
    title:SetText("KomparaLoot  " .. index .. "/" .. total)
    detail:SetText(loot and (loot.itemLink .. "\n" .. L[loot.status] ..
        (loot.winner and (" — " .. loot.winner.name .. " (" .. L[loot.winner.kind] .. " " .. loot.winner.score .. ")") or ""))
        or L.empty)
    if pending > 0 then detail:SetText(detail:GetText() .. "\n" .. L.pending .. " " .. pending) end
    actions.start:SetText(s and not raid.ended and L.stop or L.start)
    actions.start:SetEnabled(raid.isLead())
    actions.calculate:SetEnabled(raid.isLead() and s and s:canAllocate() or false)
    actions.retry:SetEnabled(raid.isLead() and not raid.ended and loot and loot.status == "no_winner" or false)
end
actions.start = button(panel, L.start, -125, -112, 145, function() addon.Raid.toggle(); refresh() end)
actions.calculate = button(panel, L.calculate, 25, -112, 145, function() addon.Raid.allocate(); refresh() end)
actions.retry = button(panel, L.retry, 150, -112, 95, function() addon.Raid.retry(index); refresh() end)
button(panel, "<", -55, -150, 40, function() index = index - 1; refresh() end)
button(panel, ">", 55, -150, 40, function() index = index + 1; refresh() end)
button(panel, "X", 185, -4, 25, function() panel:Hide() end)
function UI.refresh() if panel:IsShown() then refresh() end end
SLASH_KOMPARALOOT1 = "/komparaloot"
SlashCmdList.KOMPARALOOT = function() panel:SetShown(not panel:IsShown()); UI.refresh() end
