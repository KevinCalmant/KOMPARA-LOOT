local _, addon = ...
local Raid = {}
addon.Raid = Raid
local UI, Bags = addon.RollUI, addon.Bags
local prefix = "KomparaLoot"
local comm = {}
LibStub("AceComm-3.0"):Embed(comm)
local leader, roster, guild, attempts = nil, {}, {}, {}
local published = {}
local receive

local function fullName(name)
    if name and not name:find("-", 1, true) then return name .. "-" .. GetNormalizedRealmName() end
    return name
end

function Raid.isLead()
    return IsInRaid() and UnitIsGroupLeader("player")
end

local function send(target, ...)
    if not target then return end
    local body = "1\t" .. table.concat({...}, "\t")
    if target == roster[UnitGUID("player")] then
        receive(body, target)
    else
        comm:SendCommMessage(prefix, body, "WHISPER", target)
    end
end

Raid.send = send

local function announce(s, loot, name)
    send(name, "OPEN", s.id, loot.id, loot.attempt, loot.deadline, loot.tie and loot.tie.kind or "any", loot.itemLink)
end

receive = function(body, sender)
    if not IsInRaid() or #body > 4096 then return end
    local version, op, sid, id, attempt, a, b, link = strsplit("\t", body)
    if version ~= "1" then return end
    sender = fullName(sender)
    local guid
    for g, name in pairs(roster) do if name == sender then guid = g; break end end
    if not guid then return end
    local s = Raid.session
    attempt = tonumber(attempt)
    Raid.manageMessage(op, guid, sender, body, sid, id, attempt, a)
    if op == "SYNC" and Raid.isLead() and s and not Raid.ended then
        for _, loot in pairs(s.lootsById) do
            if loot.status == "rolling" and loot.deadline > GetServerTime() and loot.eligibleByGUID[guid] then
                announce(s, loot, sender)
                local vote = loot.votesByGUID[guid]
                if vote then send(sender, "ACK", s.id, loot.id, loot.attempt, vote.kind) end
            end
        end
    elseif op == "VOTE" and Raid.isLead() and s and sid == s.id and not Raid.ended then
        local vote = s:vote(id, attempt, guid, a)
        if vote then send(sender, "ACK", sid, id, attempt, vote.kind) end
    elseif sender == leader and sid and id and attempt and attempt >= 1 then
        local old = attempts[id]
        if old and attempt < old then return end
        if op == "ACK" or op == "CLOSE" then
            attempts[id] = attempt
            UI.close(id)
        elseif op == "OPEN" and attempt ~= old and tonumber(a) and tonumber(a) > GetServerTime()
            and (b == "any" or b == "need" or b == "greed") and link and link:find("|Hitem:", 1, true) then
            attempts[id] = attempt
            UI.close(id)
            UI.open({ id = id, deadline = tonumber(a), kind = b, link = link,
                vote = function(kind) send(sender, "VOTE", sid, id, attempt, kind) end })
        end
    end
end
comm:RegisterComm(prefix, function(_, body, channel, sender)
    if channel == "WHISPER" then receive(body, sender) end
end)

local function tick()
    local s = Raid.session
    if Raid.isLead() and s and not Raid.ended then
        for _, loot in pairs(s.lootsById) do
            if loot.status == "rolling" then s:closeRoll(loot.id, loot.attempt) end
        end
        for _, loot in pairs(s.lootsById) do
            local old = published[loot.id]
            if old and (loot.status ~= "rolling" or old.attempt ~= loot.attempt) then
                for _, name in pairs(old.players) do send(name, "CLOSE", s.id, loot.id, old.attempt) end
                published[loot.id] = nil
            end
            if loot.status == "rolling" and not published[loot.id] then
                published[loot.id] = { attempt = loot.attempt, players = loot.eligibleByGUID }
                for _, name in pairs(loot.eligibleByGUID) do announce(s, loot, name) end
            end
        end
    end
    if Raid.isLead() then Raid.publish() end
    UI.refresh()
end

local function refreshRoster()
    local previous = leader
    leader, roster, guild = nil, {}, {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local unit = "raid" .. i
            local name, realm = UnitFullName(unit)
            local guid = UnitGUID(unit)
            if name and guid then
                name = realm and realm ~= "" and name .. "-" .. realm or fullName(name)
                roster[guid] = name
                if UnitIsInMyGuild(unit) then guild[guid] = name end
                if UnitIsGroupLeader(unit) then leader = name end
            end
        end
    end
    Raid.roster, Raid.leader = roster, leader
    if leader ~= previous then
        Raid.resetManagers()
        attempts, published = {}, {}
        UI.reset()
        if leader then send(leader, "SYNC") end
    end
    tick()
end

function Raid.toggle()
    if not Raid.isLead() then return end
    local db = addon.db
    if Raid.session and not Raid.ended then
        for _, loot in pairs(Raid.session.lootsById) do
            if loot.status == "rolling" or loot.status == "waiting" or loot.status == "proposed" or loot.status == "pending_delivery" then
                print(addon.L.finishFirst)
                return
            end
        end
        Raid.ended = true
        db.raidSessions[UnitGUID("player")].ended = true
    else
        local guid = UnitGUID("player")
        local previous = db.raidSessions[guid]
        if previous then
            db.closedSessions = db.closedSessions or {}
            db.closedSessions[previous.session.id] = previous.session
        end
        db.sessionCounter = (db.sessionCounter or 0) + 1
        Raid.session = addon.State.new(guid .. "-" .. db.sessionCounter, guid, GetServerTime)
        Raid.bags = Bags.start()
        Raid.ended = false
        db.raidSessions[guid] = { session = Raid.session, bags = Raid.bags }
        published = {}
    end
end

function Raid.allocate()
    if Raid.isLead() and Raid.session and not Raid.ended then Raid.session:allocate(); tick() end
end

function Raid.retry(index)
    local s = Raid.session
    if not s or Raid.ended or not Raid.isLead() then return end
    local loot = s.lootsById[s.id .. "-" .. index]
    if loot and (Bags.canRelaunch(loot.itemGUID) or (loot.verified and Bags.find(loot.itemGUID))) and next(guild) then
        s:relaunch(loot.id, guild)
        tick()
    end
end

local function collect()
    if Raid.isLead() and Raid.session and not Raid.ended then
        Bags.update(Raid.bags, function(guid, link)
            if not next(guild) then return false end
            local loot = Raid.session:addLoot(guid, link, guild)
            if loot then loot.category = Bags.category(link) end
            return loot ~= nil
        end)
        tick()
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "GROUP_ROSTER_UPDATE", "BAG_UPDATE_DELAYED",
    "TRADE_SHOW", "TRADE_CLOSED", "ENCOUNTER_LOOT_RECEIVED", "GET_ITEM_INFO_RECEIVED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, encounter, _, link, quantity, recipient)
    if event == "TRADE_SHOW" or event == "TRADE_CLOSED" then
        Raid.tradeEvent(event)
    elseif event == "PLAYER_LOGIN" then
        addon.db.history = addon.db.history or {}
        addon.db.raidSessions = addon.db.raidSessions or {}
        local saved = addon.db.raidSessions[UnitGUID("player")]
        if saved then
            Raid.session = setmetatable(saved.session, addon.State)
            Raid.session.delegates = Raid.session.delegates or {}
            for _, loot in pairs(Raid.session.lootsById) do
                loot.category = loot.category or Bags.category(loot.itemLink)
            end
            Raid.session.now, Raid.session.random = GetServerTime, math.random
            Raid.bags, Raid.ended = saved.bags, saved.ended
        end
        refreshRoster()
        collect()
        C_Timer.NewTicker(1, tick)
    elseif event == "GROUP_ROSTER_UPDATE" then
        refreshRoster()
    elseif event == "ENCOUNTER_LOOT_RECEIVED" then
        local _, instanceType = IsInInstance()
        if recipient and instanceType == "raid" and Raid.isLead() and Raid.session and not Raid.ended
            and fullName(recipient) == roster[UnitGUID("player")] then
            Bags.signal(Raid.bags, link, quantity)
            collect()
        end
    elseif event == "BAG_UPDATE_DELAYED" or (Raid.bags and next(Raid.bags.pending)) then
        collect()
    end
end)

function Raid.review(guid)
    if not Raid.isLead() or not Raid.session or Raid.ended or not next(guild) then return end
    local item = Bags.find(guid)
    if not item or not item.link or not Raid.bags.pending[guid] or item.count ~= 1 then return end
    local loot = Raid.session:addLoot(guid, item.link, guild)
    if loot then
        loot.category, loot.verified = Bags.category(item.link), true
        Raid.bags.pending[guid] = nil
        tick()
    end
end
