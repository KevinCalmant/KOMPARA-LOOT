local _, addon = ...
local L, T = addon.L, addon.L.sim
local Sim = {}
Sim.__index = Sim
addon.Simulator = Sim

-- Private clock and deterministic rolls keep this exercise replayable.
-- Only State is shared with the raid. No raid events, messages or SavedVariables.
local function cast(sim, loot, player, kind, score)
    sim.score = score
    sim.state:vote(loot.id, loot.attempt, player, kind)
end

local function fill(sim, loot, votes)
    for player = 1, 20 do
        if loot.eligibleByGUID[player] then
            local choice = votes[player]
            cast(sim, loot, player, choice and choice[1] or "pass", choice and choice[2])
        end
    end
end

function Sim.new()
    local self = setmetatable({
        time = 0, stage = 0, history = {}, items = {}, message = T.start,
        players = { "Léa", "Max", "Nora", "Milo", "Iris", "Eden", "Sol", "Jade", "Ari", "Zia",
            "Owen", "Mira", "Léo", "Yuna", "Ori", "Lina", "Tom", "Sia", "Noé", T.you },
    }, Sim)
    local s = addon.State.new("simulation", 20, function() return self.time end,
        function() return self.score end)
    self.state = s
    s.delegates = { plate = 6, cloth = 7 }
    for i, category in ipairs({ "other", "other", "plate", "cloth", "trinket", "other" }) do
        local loot = s:addLoot("copy-" .. i, T.items[i], self.players)
        loot.category = category
        self.items[i] = loot
    end
    fill(self, self.items[1], { { "need", 98 }, { "need", 22 } })
    fill(self, self.items[2], { { "need", 72 }, { "need", 48 } })
    fill(self, self.items[3], { { "need", 38 } })
    fill(self, self.items[4], { [3] = { "need", 88 }, [4] = { "need", 88 }, [8] = { "greed", 99 } })
    fill(self, self.items[5], {})
    for player = 1, 19 do
        cast(self, self.items[6], player, "greed", player * 4)
    end
    return self
end

function Sim:vote(kind)
    if self.stage == 0 then cast(self, self.items[6], 20, kind, 83) end
end

local function expire(sim, loot)
    sim.time = loot.deadline
    sim.state:closeRoll(loot.id, loot.attempt)
end

local deliveries = { 1, 2, 3, 4, 6 }
function Sim:nextDelivery()
    return deliveries[self.stage - 8]
end

function Sim:advance(action)
    if self.done then return end
    local s, items = self.state, self.items
    if action == "interrupt" and self:nextDelivery() then
        self.message = T.waiting:format(self:nextDelivery())
        return
    end
    self.stage = self.stage + 1
    local n = self.stage
    if n == 1 then
        for _, loot in ipairs(items) do expire(self, loot) end
        self.message = T.closed
    elseif n == 2 then
        s:allocate()
        self.message = T.tie
    elseif n == 3 then
        fill(self, items[4], { [3] = { "need", 92 }, [4] = { "need", 35 } })
        expire(self, items[4])
        self.message = T.rerolled
    elseif n == 4 then
        s:relaunch(items[5].id, self.players)
        fill(self, items[5], { [5] = { "greed", 67 } })
        self.message = T.retry
    elseif n == 5 then
        expire(self, items[5])
        s:allocate()
        self.message = T.assigned
    elseif n <= 7 then
        local index = 10 - n
        local loot = items[index]
        local manager = action == "takeover" and s.leadGUID or s.delegates[loot.category]
        s:confirm(manager, loot)
        self.message = T.confirmed:format(self.players[manager], index)
    elseif n == 8 then
        -- An interrupted exchange never calls finish.
        self.message = T.interrupted
    elseif n == 9 then
        s:finish(s.leadGUID, items[5], false, self.history)
        self.message = T.cancelled
    elseif deliveries[n - 9] then
        local index = deliveries[n - 9]
        local loot = items[index]
        self.time = self.time + 1
        if action == "cancel" then
            s:finish(s.leadGUID, loot, false, self.history)
            self.message = T.skip:format(index)
            return
        end
        s:finish(s.leadGUID, loot, true, self.history)
        self.message = T.delivered:format(index, loot.winner.name)
    else
        self.message, self.done = T.complete, true
    end
end

local panel, current, auto, elapsed
local function buildPanel()
    local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    f:SetSize(660, 474)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8" })
    f:SetBackdropColor(0.035, 0.045, 0.065, 0.98)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() f:StartMoving() end)
    f:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

    local function label(x, y, width, font)
        local text = f:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
        text:SetPoint("TOPLEFT", x, -y)
        text:SetWidth(width)
        text:SetJustifyH("LEFT")
        return text
    end
    label(22, 18, 610, "GameFontNormalLarge"):SetText(T.title)
    local message = label(22, 52, 616)
    local rows = {}
    for i = 1, 6 do
        local y = 106 + (i - 1) * 32
        label(22, y, 150, "GameFontNormal"):SetText(i .. "   " .. T.items[i])
        rows[i] = { label(176, y, 175), label(354, y, 205), label(560, y, 88) }
    end
    local log = label(22, 355, 616)
    local play, step, choices = nil, nil, {}
    local context = label(22, 311, 145, "GameFontNormal")
    local actions = {}
    local function render()
        local sim = current
        message:SetText(sim.message)
        for i, loot in ipairs(sim.items) do
            local w = loot.winner
            local manager = sim.state.delegates[loot.category]
            rows[i][1]:SetText(loot.tie and T.tieLabel or L[loot.status])
            local result = ""
            if w then
                result = w.name .. "   " .. L[w.kind] .. " " .. w.score
            elseif loot.tie then
                result = "Nora 88   /   Milo 88"
            else
                local need, greed = 0, 0
                for _, vote in pairs(loot.votesByGUID) do
                    if vote.kind == "need" then need = need + 1 end
                    if vote.kind == "greed" then greed = greed + 1 end
                end
                result = L.need .. " " .. need .. "   " .. L.greed .. " " .. greed
            end
            rows[i][2]:SetText(result)
            rows[i][3]:SetText(manager and sim.players[manager] or T.you)
        end
        local entries = {}
        for _, h in ipairs(sim.history) do
            table.insert(entries, "#" .. h.id:match("(%d+)$") .. " " .. h.name)
        end
        log:SetText(T.log .. " (" .. #entries .. ")   " .. table.concat(entries, "   •   "))
        if sim.done then auto = false end
        play:SetText(auto and T.pause or T.auto)
        play:SetEnabled(not sim.done)
        step:SetEnabled(not sim.done)
        for _, b in ipairs(choices) do
            b:SetShown(sim.stage == 0)
            b:SetEnabled(not sim.items[6].votesByGUID[20])
        end
        local delivery = sim:nextDelivery()
        local confirm = sim.stage == 5 or sim.stage == 6
        local index = delivery or (confirm and 9 - sim.stage) or (sim.stage == 0 and 6)
        context:SetText(index and (index .. "   " .. T.items[index]) or "")
        actions.takeover:SetShown(confirm)
        for _, key in ipairs({ "done", "interrupt", "cancel" }) do
            actions[key]:SetShown(delivery ~= nil)
        end
    end
    local function button(text, x, y, width, click)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(width, 28)
        b:SetPoint("TOPLEFT", x, -y)
        b:SetText(text)
        b:SetScript("OnClick", function()
            click()
            if current then render() end
        end)
        return b
    end
    for i, key in ipairs({ "done", "interrupt", "cancel", "takeover" }) do
        actions[key] = button(T[key] or L[key], 175 + ((i - 1) % 3) * 155, 304, 148, function()
            auto = false
            current:advance(key)
        end)
    end
    for i, kind in ipairs({ "need", "greed", "pass" }) do
        choices[i] = button(L[kind], 175 + (i - 1) * 155, 304, 148, function() current:vote(kind) end)
    end
    step = button(T.step, 20, 421, 160, function() auto = false; current:advance() end)
    play = button(T.auto, 187, 421, 150, function() auto, elapsed = not auto, 0 end)
    button(T.reset, 344, 421, 157, function() current, auto = Sim.new(), false end)
    button(T.exit, 508, 421, 130, function() f:Hide() end)
    f:SetScript("OnHide", function() current, auto = nil, false end)
    f:SetScript("OnUpdate", function(_, dt)
        if not auto then return end
        elapsed = elapsed + dt
        if elapsed >= 3 then
            elapsed = 0
            current:advance()
            render()
        end
    end)
    f.render = render
    return f
end

SLASH_KOMPARALOOT2 = "/kl"
local openPanel = SlashCmdList.KOMPARALOOT
SlashCmdList.KOMPARALOOT = function(input)
    local command = (input or ""):lower():match("^%s*(.-)%s*$")
    if command == "simulate" then
        panel = panel or buildPanel()
        current, auto = current or Sim.new(), false
        panel:Show()
        panel.render()
    elseif command == "simulate stop" then
        if panel then panel:Hide() end
    else
        openPanel(input)
    end
end
