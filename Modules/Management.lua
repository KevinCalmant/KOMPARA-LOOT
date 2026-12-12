local _, addon = ...
local Raid, Bags = addon.Raid, addon.Bags
local peers, sent, received, resetRevision = {}, {}, {}, 0

local resets = {}

local function nextRevision()
    addon.db.viewRevision = (addon.db.viewRevision or 0) + 1
    return addon.db.viewRevision
end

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
    for guid, reset in pairs(resets) do
        if not Raid.roster[guid] then
            resets[guid] = nil
        elseif GetServerTime() >= reset.retry then
            reset.retry = GetServerTime() + 10
            Raid.send(Raid.roster[guid], "RESET", reset.revision)
        end
    end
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
        if Raid.roster[guid] then
            -- A tombstone also needs acknowledgement when access is revoked.
            for id in pairs(previous) do if not rows[id] then rows[id] = false end end
            for id, row in pairs(rows) do
                local entry = previous[id]
                if not entry or row ~= entry.row then
                    entry = { row = row, revision = nextRevision(), retry = 0 }
                    previous[id] = entry
                end
                if entry.retry and GetServerTime() >= entry.retry then
                    entry.retry = GetServerTime() + 10
                    Raid.send(Raid.roster[guid], row and "VIEW" or "DROP", row or id, entry.revision)
                end
            end
            sent[guid] = previous
        else
            sent[guid] = nil
        end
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
        local token = body:match("\t(%d+)$")
        if not sid then return end
        if token then
            Raid.send(sender, "SEEN", sid, token)
            local number = tonumber(token)
            if number <= resetRevision or number <= (received[sid] or 0) then return end
            received[sid] = number -- retain even after DROP to reject stale VIEWs
        elseif received[sid] or resetRevision > 0 then
            return
        end
        updateView(op, token and body:sub(8, -#token - 2) or body:sub(8))
        addon.RollUI.refresh()
    elseif Raid.isLead() and op == "SEEN" then
        if sid == "RESET" then
            if resets[guid] and resets[guid].revision == tonumber(id) then resets[guid] = nil end
            return
        end
        local entry = sent[guid] and sent[guid][sid]
        if entry and entry.revision == tonumber(id) then
            entry.retry = nil
            if not entry.row then sent[guid][sid] = nil end
        end
    elseif op == "RESET" and sender == Raid.leader then
        local number = tonumber(sid)
        if not number then return end
        Raid.send(sender, "SEEN", "RESET", number)
        if number <= resetRevision then return end
        resetRevision = number
        for i = #Raid.remote, 1, -1 do
            if (received[Raid.remote[i].id] or 0) <= number then table.remove(Raid.remote, i) end
        end
        addon.RollUI.refresh()
    elseif op == "HELLO" and sender == Raid.leader then
        Raid.send(sender, "SYNC")
    elseif Raid.isLead() and op == "SYNC" then
        peers[guid], sent[guid] = sender, nil
        if sender ~= Raid.leader then resets[guid] = { revision = nextRevision(), retry = 0 } end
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

function Raid.sync()
    if not Raid.isLead() and Raid.leader then Raid.send(Raid.leader, "SYNC") end
end

function Raid.action(loot, action)
    if not loot then return end
    Raid.send(Raid.leader, "MANAGE", loot.id:match("^(.*)%-%d+$"), loot.id, loot.attempt, action)
end

function Raid.resetManagers()
    peers, sent, Raid.remote = {}, {}, {}
    received, resetRevision, resets = {}, 0, {}
    if Raid.isLead() then
        for guid, name in pairs(Raid.roster) do
            if guid ~= UnitGUID("player") then Raid.send(name, "HELLO") end
        end
    end
end

local trade
local function pending(loot)
    local s = Raid.session
    return s and s.leadGUID == UnitGUID("player") and loot and s.lootsById[loot.id] == loot and loot.status == "pending_delivery"
end

function Raid.trade(loot)
    if trade and (trade.open or GetServerTime() < trade.expires) then return false end
    trade = nil
    if not Raid.isLead() or not pending(loot) or InCombatLockdown() then return false end
    local item = Bags.find(loot.itemGUID)
    if not Bags.equipment(item) or item.locked then return false end
    local manual = not Bags.tradeable(item)
    if manual and not (loot.authorized and loot.authorized[loot.winner.guid]) then return false end
    if not InitiateTrade or not CheckInteractDistance then return false end
    for i = 1, GetNumGroupMembers() do
        local unit = "raid" .. i
        if UnitGUID(unit) == loot.winner.guid and UnitIsConnected(unit) and CheckInteractDistance(unit, 2) then
            trade = { loot = loot, expires = GetServerTime() + 10, manual = manual }
            if InitiateTrade(unit) == false then trade = nil; return false end
            return true
        end
    end
    return false
end

function Raid.tradeEvent(event)
    local request = trade
    if event == "TRADE_CLOSED" then trade = nil; return end
    if event ~= "TRADE_SHOW" or not request or request.open then return end
    if GetServerTime() >= request.expires then trade = nil; return end
    local loot = request.loot
    if not Raid.isLead() or not Raid.roster[loot.winner.guid] or UnitGUID("NPC") ~= loot.winner.guid then
        trade = nil
        return
    end
    request.open = true
    if request.manual then
        local copy = Bags.find(loot.itemGUID)
        if copy and not copy.locked and pending(loot) then
            print(addon.L.placeManually:format(loot.itemLink, addon.L.location:format(copy.bag, copy.slot), loot.winner.name))
        end
        return
    end
    if not ClickTradeButton or not GetTradePlayerItemLink or not C_Container.PickupContainerItem then return end
    if not pending(loot) or InCombatLockdown()
        or GetCursorInfo() or GetTradePlayerItemLink(1) then return end
    local item = Bags.find(loot.itemGUID)
    if not Bags.tradeable(item) then return end
    C_Container.PickupContainerItem(item.bag, item.slot)
    if CursorHasItem() then
        ClickTradeButton(1)
        if CursorHasItem() then ClearCursor() end
    end
end

-- TRADE_CLOSED also fires on cancellation. Only explicit confirmation writes history.
function Raid.finish(loot, delivered)
    if (IsInRaid() and not Raid.isLead()) or not pending(loot) then return false end
    if delivered and loot.winner.guid ~= UnitGUID("player") and Bags.find(loot.itemGUID) then return false end
    return Raid.session:finish(UnitGUID("player"), loot, delivered, addon.db.history)
end
