local _, addon = ...
local Raid, Bags = addon.Raid, addon.Bags
local peers, sent = {}, {}
Raid.remote = {}
Raid.categories = { "cloth", "leather", "mail", "plate", "trinket", "weapon", "other" }

function Raid.members()
    local names = {}
    for guid, name in pairs(peers) do
        if Raid.roster[guid] == name and guid ~= UnitGUID("player") then
            table.insert(names, name)
        end
    end
    table.sort(names)
    return names
end

function Raid.delegate(category, name)
    local s = Raid.session
    if not Raid.isLead() or not s or Raid.ended then return end
    local target
    if name then
        for guid, member in pairs(peers) do
            if member == name and Raid.roster[guid] == name then target = guid end
        end
        if not target then return end
    end
    s.delegates[category] = target
    Raid.publish()
end

function Raid.results(loot)
    local lines = {}
    for guid, vote in pairs(loot.votesByGUID) do
        table.insert(lines, loot.eligibleByGUID[guid] .. " " .. addon.L[vote.kind] .. " " .. (vote.score or ""))
    end
    table.sort(lines)
    return table.concat(lines, ", ")
end

local function inBatch(s, loot)
    return loot.batchId == s.activeBatchId and s:canAllocate()
end

-- Send only changed rows to the current manager. Empty snapshots revoke access.
function Raid.publish()
    local s = Raid.session
    local snapshots = {}
    local ready = s and s:canAllocate()
    if s and not Raid.ended then
        for i = 1, s.nextLootId do
            local loot = s.lootsById[s.id .. "-" .. i]
            local guid = s.delegates[loot.category]
            if guid and Raid.roster[guid] then
                local w = loot.winner
                snapshots[guid] = snapshots[guid] or {}
                snapshots[guid][loot.id] = table.concat({ loot.id, loot.attempt, loot.category,
                    loot.status, loot.itemLink, w and w.name or "-", w and w.kind or "-",
                    w and w.score or 0, ready and loot.batchId == s.activeBatchId and 1 or 0,
                    loot.status ~= "rolling" and Raid.results(loot) or "-" }, "\t")
            end
        end
    end
    for guid in pairs(sent) do snapshots[guid] = snapshots[guid] or {} end
    for guid, rows in pairs(snapshots) do
        local previous = sent[guid] or {}
        for id in pairs(previous) do
            if not rows[id] then Raid.send(Raid.roster[guid], "DROP", id) end
        end
        for id, row in pairs(rows) do
            if row ~= previous[id] then Raid.send(Raid.roster[guid], "VIEW", row) end
        end
        sent[guid] = rows
    end
end

local function updateView(op, body)
    local id, attempt, category, status, link, name, kind, score, ready, results = strsplit("\t", body)
    if not id then return end
    for i, row in ipairs(Raid.remote) do
        if row.id == id then table.remove(Raid.remote, i); break end
    end
    if op == "DROP" or not ready or not addon.L[category] or not addon.L[status] then return end
    local loot = { id = id, attempt = tonumber(attempt), category = category,
        status = status, itemLink = link, ready = ready == "1", results = results or "" }
    if name ~= "-" and addon.L[kind] then loot.winner = { name = name, kind = kind, score = score } end
    table.insert(Raid.remote, loot)
    table.sort(Raid.remote, function(a, b)
        return (tonumber(a.id:match("(%d+)$")) or 0) < (tonumber(b.id:match("(%d+)$")) or 0)
    end)
end

function Raid.manageMessage(op, guid, sender, body, sid, id, attempt, action)
    if (op == "VIEW" or op == "DROP") and sender == Raid.leader and not Raid.isLead() then
        updateView(op, body:sub(8))
        addon.RollUI.refresh()
    elseif op == "RESET" and sender == Raid.leader then
        Raid.remote = {}
    elseif op == "HELLO" and sender == Raid.leader then
        Raid.remote = {}
        Raid.send(sender, "SYNC")
    elseif Raid.isLead() and op == "SYNC" then
        peers[guid], sent[guid] = sender, nil
        if sender ~= Raid.leader then Raid.send(sender, "RESET") end
        Raid.publish()
    elseif Raid.isLead() and op == "MANAGE" then
        local s = Raid.session
        local loot = s and s.lootsById[id]
        if s and sid == s.id and not Raid.ended and s:canManage(guid, loot) and loot.attempt == attempt then
            if action == "confirm" then s:confirm(guid, loot)
            elseif action == "allocate" and inBatch(s, loot) then Raid.allocate()
            elseif action == "retry" then Raid.retry(id:match("(%d+)$")) end
            Raid.publish()
        end
    end
end

function Raid.action(loot, action)
    if not loot then return end
    Raid.send(Raid.leader, "MANAGE", loot.id:match("^(.*)%-%d+$"), loot.id, loot.attempt, action)
end

function Raid.resetManagers()
    peers, sent, Raid.remote = {}, {}, {}
    if Raid.isLead() then
        for guid, name in pairs(Raid.roster) do
            if guid ~= UnitGUID("player") then Raid.send(name, "HELLO") end
        end
    end
end

local trade
local function pending(loot)
    local s = Raid.session
    return Raid.isLead() and s and s.lootsById[loot.id] == loot and loot.status == "pending_delivery"
end

function Raid.trade(loot)
    trade = nil
    if not pending(loot) or InCombatLockdown() or not Bags.find(loot.itemGUID) then return false end
    if not InitiateTrade or not CheckInteractDistance then return false end
    for i = 1, GetNumGroupMembers() do
        local unit = "raid" .. i
        if UnitGUID(unit) == loot.winner.guid and UnitIsConnected(unit) and CheckInteractDistance(unit, 2) then
            trade = { loot = loot, expires = GetServerTime() + 15 }
            InitiateTrade(unit)
            return true
        end
    end
    return false
end

function Raid.tradeEvent(event)
    local request = trade
    trade = nil
    if event ~= "TRADE_SHOW" or not request or GetServerTime() >= request.expires then return end
    local loot = request.loot
    if not ClickTradeButton or not GetTradePlayerItemLink or not C_Container.PickupContainerItem then return end
    if not pending(loot) or UnitGUID("NPC") ~= loot.winner.guid or InCombatLockdown()
        or GetCursorInfo() or GetTradePlayerItemLink(1) then return end
    local item = Bags.find(loot.itemGUID)
    if not item or item.locked or item.count ~= 1 then return end
    C_Container.PickupContainerItem(item.bag, item.slot)
    if CursorHasItem() then
        ClickTradeButton(1)
        if CursorHasItem() then ClearCursor() end
    end
end

-- TRADE_CLOSED also fires on cancellation. Only explicit confirmation writes history.
function Raid.finish(loot, delivered)
    if not pending(loot) then return false end
    if delivered and loot.winner.guid ~= UnitGUID("player") and Bags.find(loot.itemGUID) then return false end
    return Raid.session:finish(UnitGUID("player"), loot, delivered, addon.db.history)
end
