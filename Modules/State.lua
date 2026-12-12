local _, addon = ...

local State = {}
State.__index = State
addon.State = State

local ROLL_DURATION = 30

function State.new(sessionId, leadGUID, now, random)
    return setmetatable({
        id = sessionId,
        leadGUID = leadGUID,
        now = now,
        random = random or math.random,
        delegates = {},
        batches = {},
        lootsById = {},
        lootIdsByItemGUID = {},
        nextBatchId = 0,
        nextLootId = 0,
        openSeq = 0,
    }, State)
end

local function collectingBatch(session)
    if not session.activeBatchId then
        session.nextBatchId = session.nextBatchId + 1
        session.activeBatchId = session.nextBatchId
        session.batches[session.activeBatchId] = {
            id = session.activeBatchId,
            phase = "collecting",
            lootIds = {},
        }
    end
    return session.batches[session.activeBatchId]
end

local function openRoll(loot, eligibleByGUID, now)
    loot.eligibleByGUID = {}
    for guid, name in pairs(eligibleByGUID) do
        loot.eligibleByGUID[guid] = name
    end
    loot.attempt = loot.attempt + 1
    loot.deadline = now + ROLL_DURATION
    loot.votesByGUID = {}
    loot.status = "rolling"
end

local function addToBatch(session, batch, loot)
    session.openSeq = session.openSeq + 1
    loot.openSeq = session.openSeq
    loot.batchId = batch.id
    table.insert(batch.lootIds, loot.id)
end

function State:addLoot(itemGUID, itemLink, eligibleByGUID)
    if not itemGUID or self.lootIdsByItemGUID[itemGUID] then
        return nil
    end

    self.nextLootId = self.nextLootId + 1
    local loot = {
        id = self.id .. "-" .. self.nextLootId,
        itemGUID = itemGUID,
        itemLink = itemLink,
        attempt = 0,
    }
    self.lootsById[loot.id] = loot
    self.lootIdsByItemGUID[itemGUID] = loot.id
    addToBatch(self, collectingBatch(self), loot)
    openRoll(loot, eligibleByGUID, self.now())
    return loot
end

local function activeRoll(session, lootId, attempt)
    local loot = session.lootsById[lootId]
    if loot and loot.status == "rolling" and loot.attempt == attempt then
        return loot
    end
end

function State:vote(lootId, attempt, guid, kind)
    local loot = activeRoll(self, lootId, attempt)
    if not loot or self.now() >= loot.deadline or not loot.eligibleByGUID[guid] then
        return nil
    end
    if kind ~= "need" and kind ~= "greed" and kind ~= "pass" then
        return nil
    end
    if kind ~= "pass" and loot.tie and kind ~= loot.tie.kind then
        return nil
    end

    local vote = loot.votesByGUID[guid]
    if not vote then
        vote = { kind = kind }
        if kind ~= "pass" then
            vote.score = self.random(1, 100)
        end
        loot.votesByGUID[guid] = vote
    end
    return vote
end

local function candidates(loot)
    local result = {}
    for guid, vote in pairs(loot.votesByGUID) do
        if vote.kind ~= "pass" then
            table.insert(result, {
                guid = guid,
                name = loot.eligibleByGUID[guid],
                kind = vote.kind,
                score = vote.score,
            })
        end
    end
    return result
end

local function award(session, loot, winner)
    loot.winner = winner
    loot.tie = nil
    loot.status = session.delegates[loot.category] and "proposed" or "pending_delivery"
end

local function allocationCounts(session)
    local counts = {}
    for _, loot in pairs(session.lootsById) do
        if loot.status == "proposed" or loot.status == "pending_delivery" or loot.status == "delivered" then
            local guid = loot.winner.guid
            counts[guid] = (counts[guid] or 0) + 1
        end
    end
    return counts
end

local function bestCandidates(entries, counts)
    local best = {}
    local bestRank, bestCount, bestScore
    for _, entry in ipairs(entries) do
        local rank = entry.kind == "need" and 1 or 2
        local count = counts[entry.guid] or 0
        if not bestRank
            or rank < bestRank
            or (rank == bestRank and count < bestCount)
            or (rank == bestRank and count == bestCount and entry.score > bestScore)
        then
            best = { entry }
            bestRank, bestCount, bestScore = rank, count, entry.score
        elseif rank == bestRank and count == bestCount and entry.score == bestScore then
            table.insert(best, entry)
        end
    end
    return best
end

local function openTie(loot, best, now)
    local eligible = {}
    for _, candidate in ipairs(best) do
        eligible[candidate.guid] = candidate.name
    end
    loot.tie = { kind = best[1].kind }
    openRoll(loot, eligible, now)
end

local function advanceAllocation(session, batch, now)
    local counts = allocationCounts(session)
    while batch.cursor <= #batch.disputedLootIds do
        local loot = session.lootsById[batch.disputedLootIds[batch.cursor]]
        local best = bestCandidates(candidates(loot), counts)
        if #best > 1 then
            openTie(loot, best, now)
            return
        end

        local winner = best[1]
        award(session, loot, winner)
        counts[winner.guid] = (counts[winner.guid] or 0) + 1
        batch.cursor = batch.cursor + 1
    end
    batch.phase = "allocated"
    session.allocatingBatchId = nil
end

function State:closeRoll(lootId, attempt)
    local loot = activeRoll(self, lootId, attempt)
    local now = self.now()
    if not loot or now < loot.deadline then
        return false
    end

    local entries = candidates(loot)
    if not loot.tie then
        loot.status = #entries > 0 and "waiting" or "no_winner"
        return true
    end

    local best = bestCandidates(entries, {})
    if #best > 1 then
        openTie(loot, best, now)
        return true
    end
    if #best == 1 then
        award(self, loot, best[1])
    else
        loot.tie = nil
        loot.status = "no_winner"
    end
    local batch = self.batches[loot.batchId]
    batch.cursor = batch.cursor + 1
    advanceAllocation(self, batch, now)
    return true
end

function State:relaunch(lootId, eligibleByGUID)
    local loot = self.lootsById[lootId]
    if not loot or loot.status ~= "no_winner" then
        return nil
    end

    local batch = collectingBatch(self)
    if loot.batchId ~= batch.id then
        addToBatch(self, batch, loot)
    end
    openRoll(loot, eligibleByGUID, self.now())
    return loot
end

function State:canAllocate()
    local batch = self.batches[self.activeBatchId]
    if self.allocatingBatchId or not batch or #batch.lootIds == 0 then
        return false
    end
    for _, lootId in ipairs(batch.lootIds) do
        if self.lootsById[lootId].status == "rolling" then
            return false
        end
    end
    return true
end

function State:allocate()
    if not self:canAllocate() then
        return nil
    end

    local batch = self.batches[self.activeBatchId]
    batch.phase = "allocating"
    batch.disputedLootIds = {}
    batch.cursor = 1
    self.allocatingBatchId = batch.id
    self.activeBatchId = nil
    collectingBatch(self)

    -- The batch records loots in opening order. Resolve every sole candidate first.
    for _, lootId in ipairs(batch.lootIds) do
        local loot = self.lootsById[lootId]
        if loot.status == "waiting" then
            local entries = candidates(loot)
            if #entries == 1 then
                award(self, loot, entries[1])
            else
                table.insert(batch.disputedLootIds, lootId)
            end
        end
    end
    advanceAllocation(self, batch, self.now())
    return batch
end


function State:canManage(actor, loot)
    return loot and actor and (actor == self.leadGUID or self.delegates[loot.category] == actor)
end

function State:confirm(actor, loot)
    if not self:canManage(actor, loot) or loot.status ~= "proposed" then return false end
    loot.status = "pending_delivery"
    return true
end

function State:finish(actor, loot, delivered, history)
    if actor ~= self.leadGUID or not loot or loot.status ~= "pending_delivery" then return false end
    if delivered then
        local w = loot.winner
        table.insert(history, {
            time = self.now(), id = loot.id, itemGUID = loot.itemGUID, itemLink = loot.itemLink,
            name = w.name, guid = w.guid, kind = w.kind, score = w.score,
        })
        loot.status = "delivered"
    else
        loot.status = "cancelled"
    end
    return true
end
