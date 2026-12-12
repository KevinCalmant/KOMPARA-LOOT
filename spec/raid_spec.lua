-- Exercise the runtime entry points with an isolated WoW environment.
local function loadIn(env, file, addon)
    local chunk
    if setfenv then
        chunk = assert(loadfile(file))
        setfenv(chunk, env)
    else
        chunk = assert(loadfile(file, "t", env))
    end
    chunk("KomparaLoot", addon)
end

describe("raid collection and voting", function()
    local link = "|cffaabbcc|Hitem:123:0|h[Gloves]|h|r"
    local function setupRaid()
        local h = { now = 100, items = {}, messages = {}, opened = {} }
        local function noop() end
        local env = setmetatable({
            print = noop,
            NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0,
            GetServerTime = function() return h.now end,
            UnitGUID = function(unit) return unit == "raid2" and "peer" or "lead" end,
            UnitFullName = function(unit) return unit == "raid2" and "Bob" or "Alice", "Realm" end,
            GetNormalizedRealmName = function() return "Realm" end,
            GetNumGroupMembers = function() return 2 end,
            UnitIsGroupLeader = function(unit) return not h.demoted and unit ~= "raid2" end,
            UnitIsInMyGuild = function() return true end,
            IsInRaid = function() return true end,
            IsInInstance = function() return true, "raid" end,
            CreateFrame = function() return { RegisterEvent = noop, SetScript = function(_, _, fn) h.event = fn end } end,
            C_Timer = { NewTicker = function(_, fn) h.tick = fn end },
            strsplit = function(_, body)
                local fields = {}
                for value in body:gmatch("[^\t]+") do table.insert(fields, value) end
                return (table.unpack or unpack)(fields)
            end,
            LibStub = function() return { Embed = function(_, comm)
                function comm:RegisterComm(_, fn) h.receive = fn end
                function comm:SendCommMessage(_, body, channel, target)
                    table.insert(h.messages, { target, body, channel })
                end
            end } end,
            ItemLocation = { CreateFromBagAndSlot = function(_, _, slot) return slot end },
            C_Container = {
                GetContainerNumSlots = function() return 6 end,
                GetContainerItemInfo = function(_, slot)
                    if h.items[slot] then return { hyperlink = link, stackCount = 1 } end
                end,
            },
            C_Item = {
                GetItemGUID = function(slot) return h.items[slot] end,
                GetItemInfo = function() return nil,nil,nil,nil,nil,nil,nil,nil,"INVTYPE_HAND",nil,nil,nil,nil,2 end,
                IsBound = function() return h.bound or false end,
            },
        }, { __index = _G })
        local addon = { db = {}, RollUI = { refresh = noop, reset = noop, close = noop,
            open = function(request) table.insert(h.opened, request) end } }
        addon.L = {}
        loadIn(env, "Locales/enUS.lua", addon)
        for _, module in ipairs({ "State", "RaidLoot", "Raid", "Management" }) do
            loadIn(env, "Modules/" .. module .. ".lua", addon)
        end
        h.event(nil, "PLAYER_LOGIN")
        h.items[1] = "baseline"
        addon.Raid.toggle()
        h.raid = addon.Raid
        h.env, h.db, h.addon = env, addon.db, addon
        function h.signal(qty)
            h.event(nil, "ENCOUNTER_LOOT_RECEIVED", 1, 123, link, qty, "Alice")
        end
        return h
    end

    it("opens per copy, validates sender, acknowledges and allocates after expiry", function()
        local h = setupRaid()
        h.signal(2)
        h.items[1], h.items[2], h.items[3] = "newA", "baseline", "newB"
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(2, #h.opened)
        local request = h.opened[1]
        local s = h.raid.session
        local loot = s.lootsById[request.id]
        local body = table.concat({ "1", "VOTE", s.id, loot.id, 1, "need" }, "\t")
        h.receive("KomparaLoot", body, "WHISPER", "Unknown")
        assert.is_nil(next(loot.votesByGUID))
        h.receive("KomparaLoot", body, "WHISPER", "Bob-Realm")
        assert.equals("need", loot.votesByGUID.peer.kind)
        assert.matches("ACK", h.messages[#h.messages][2])
        h.opened[2].vote("pass")
        h.now = 130
        h.tick()
        h.raid.allocate()
        assert.equals("Bob-Realm", loot.winner.name)
        assert.equals("no_winner", s.lootsById[h.opened[2].id].status)
        h.raid.retry(tonumber(h.opened[2].id:match("(%d+)$")))
        assert.equals(3, #h.opened)
    end)

    it("accepts bag-first evidence and holds soulbound copies for verification", function()
        local h = setupRaid()
        h.items[2] = "new"
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(0, #h.opened)
        h.bound = true
        h.signal(1)
        assert.equals(link, h.raid.bags.pending.new)
        assert.equals(0, #h.opened)
        h.bound = false
        h.demoted = true
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(0, #h.opened)
        h.demoted = false
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(1, #h.opened)
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(1, #h.opened)
    end)

    it("waits for evidence for both identical arrivals before opening either", function()
        local h = setupRaid()
        h.items[2], h.items[3] = "one", "two"
        h.signal(1)
        assert.equals(0, #h.opened)
        h.signal(1)
        assert.equals(2, #h.opened)
    end)

    it("only accepts leader windows and remembers an out-of-order close", function()
        local h = setupRaid()
        local open = table.concat({ "1", "OPEN", "session", "session-1", "1", "130", "any", link }, "\t")
        h.receive("KomparaLoot", open, "WHISPER", "Bob-Realm")
        assert.equals(0, #h.opened)
        h.receive("KomparaLoot", "1\tCLOSE\tsession\tsession-1\t1", "WHISPER", "Alice-Realm")
        h.receive("KomparaLoot", open, "WHISPER", "Alice-Realm")
        assert.equals(0, #h.opened)
        open = open:gsub("session%-1\t1", "session-1\t2")
        h.receive("KomparaLoot", open, "WHISPER", "Alice-Realm")
        h.receive("KomparaLoot", open, "WHISPER", "Alice-Realm")
        assert.equals(1, #h.opened)
    end)

    local function awarded(h)
        h.items[2] = "copy"
        h.signal(1)
        local s = h.raid.session
        local loot = s.lootsById[h.opened[1].id]
        s:vote(loot.id, 1, "peer", "need")
        h.now = 130
        h.tick()
        h.raid.allocate()
        return loot
    end

    it("limits trade placement to the correct recipient and relocated item GUID", function()
        local h = setupRaid()
        local loot = awarded(h)
        local env = h.env
        local recipient, placed, slot
        local guid = env.UnitGUID
        env.UnitGUID = function(unit) if unit == "NPC" then return recipient end return guid(unit) end
        env.InCombatLockdown = function() return false end
        env.UnitIsConnected = function() return true end
        env.CheckInteractDistance = function() return false end
        env.InitiateTrade = function(unit) assert.equals("raid2", unit) end
        env.GetCursorInfo = function() end
        env.GetTradePlayerItemLink = function() end
        env.C_Container.PickupContainerItem = function(_, n) slot = n end
        env.CursorHasItem = function() return not placed end
        env.ClickTradeButton = function(n) placed = n end
        assert.is_false(h.raid.trade(loot))
        env.CheckInteractDistance = function() return true end
        assert.is_true(h.raid.trade(loot))
        recipient = "other"
        h.event(nil, "TRADE_SHOW")
        assert.is_nil(slot)
        recipient = "peer"
        assert.is_true(h.raid.trade(loot))
        h.bound = true
        h.event(nil, "TRADE_SHOW")
        assert.is_nil(slot)
        h.event(nil, "TRADE_CLOSED")
        assert.is_false(h.raid.trade(loot))
        h.bound = false
        assert.is_true(h.raid.trade(loot))
        h.now = h.now + 10
        assert.is_true(h.raid.trade(loot))
        local s = h.raid.session
        local other = s:addLoot("another", link, h.raid.roster)
        other.status, other.winner = "pending_delivery", loot.winner
        h.items[3] = "another"
        assert.is_false(h.raid.trade(other))
        h.items[3] = nil
        h.items[2], h.items[5] = "another", "copy"
        h.event(nil, "TRADE_SHOW")
        assert.equals(5, slot)
        assert.equals(1, placed)
        assert.is_false(h.raid.trade(other))
        h.event(nil, "TRADE_CLOSED")
        assert.equals("pending_delivery", loot.status)
        assert.is_false(h.raid.finish(loot, true))
        assert.equals(0, #h.db.history)
        h.items[5] = nil
        assert.is_true(h.raid.finish(loot, true))
        h.event(nil, "PLAYER_LOGIN")
        assert.equals("copy", h.db.history[1].itemGUID)
        assert.equals("Bob-Realm", h.db.history[1].name)
        assert.is_false(h.raid.finish(loot, true))
    end)

    it("accepts scoped requests and revokes delegated access", function()
        local h = setupRaid()
        local r, s = h.raid, h.raid.session
        local function bob(...)
            h.receive("KomparaLoot", table.concat({"1", ...}, "\t"), "WHISPER", "Bob-Realm")
        end
        r.delegate("other", "Bob-Realm")
        assert.is_nil(s.delegates.other)
        bob("SYNC")
        r.delegate("other", "Bob-Realm")
        h.items[2] = "copy"
        h.signal(1)
        local loot = s.lootsById[h.opened[1].id]
        s:vote(loot.id, 1, "peer", "need")
        h.now = 130
        h.tick()
        bob("MANAGE", s.id, loot.id, 1, "allocate")
        assert.equals("proposed", loot.status)
        assert.matches("VIEW", h.messages[#h.messages][2])
        r.delegate("other", nil)
        assert.matches("DROP", h.messages[#h.messages][2])
        bob("MANAGE", s.id, loot.id, 1, "confirm")
        assert.equals("proposed", loot.status)
        r.action(loot, "confirm")
        assert.equals("pending_delivery", loot.status)
        r.toggle()
        assert.is_false(r.ended)
    end)

    it("renders a manager row only from the leader and drops it on revocation", function()
        local h = setupRaid()
        local r = h.raid
        r.isLead = function() return false end
        local row = table.concat({"1", "VIEW", "lead-1-2", 1, "plate", "proposed",
            link, "Bob-Realm", "need", 38, 0, "Bob-Realm Need 38"}, "\t")
        h.receive("KomparaLoot", row, "WHISPER", "Bob-Realm")
        assert.equals(0, #r.remote)
        h.receive("KomparaLoot", row, "WHISPER", "Alice-Realm")
        assert.equals("lead-1-2", r.remote[1].id)
        assert.equals("Bob-Realm", r.remote[1].winner.name)
        h.receive("KomparaLoot", "1\tDROP\tlead-1-2", "WHISPER", "Alice-Realm")
        assert.equals(0, #r.remote)
    end)

    it("opens a reviewed copy only once", function()
        local h = setupRaid()
        h.bound = true
        h.items[2] = "copy"
        h.signal(1)
        h.raid.review("copy")
        h.raid.review("copy")
        assert.equals(1, #h.opened)
        assert.is_nil(h.raid.bags.pending.copy)
    end)

    it("rechecks manually verified recipients on every retry", function()
        local h = setupRaid()
        h.env.GetNumGroupMembers = function() return 1 end
        h.event(nil, "GROUP_ROSTER_UPDATE")
        h.bound, h.items[2] = true, "one"
        h.signal(1)
        h.raid.review("one")
        h.now = 130
        h.env.GetNumGroupMembers = function() return 2 end
        h.event(nil, "GROUP_ROSTER_UPDATE")
        local s = h.raid.session
        local loot = s.lootsById[h.opened[1].id]
        h.raid.retry(1)
        assert.equals("no_winner", loot.status)
        assert.equals(link, h.raid.bags.pending.one)
        h.raid.review("one")
        assert.equals(2, loot.attempt)
        assert.is_nil(s:vote(loot.id, 2, "peer", "need"))
    end)

    it("allows an originally approved player to return after missing one retry", function()
        local h = setupRaid()
        h.bound, h.items[2] = true, "one"
        h.signal(1)
        h.raid.review("one")
        local loot = h.raid.session.lootsById[h.opened[1].id]
        for _, count in ipairs({1, 2}) do
            h.now = h.now + 30
            h.env.GetNumGroupMembers = function() return count end
            h.event(nil, "GROUP_ROSTER_UPDATE")
            h.raid.retry(1)
            h.raid.review("one")
            assert.equals("Bob-Realm", loot.authorized.peer)
            assert.equals(count == 2, loot.eligibleByGUID.peer ~= nil)
        end
    end)

    it("keeps a copy pending until its item data loads", function()
        local h = setupRaid()
        local info = h.env.C_Item.GetItemInfo
        h.env.C_Item.GetItemInfo = function() end
        h.items[2] = "one"
        h.signal(1)
        h.raid.review("one")
        h.raid.toggle()
        assert.is_false(h.raid.ended)
        assert.equals(link, h.raid.bags.pending.one)
        assert.equals(0, #h.opened)
        h.env.C_Item.GetItemInfo = info
        h.event(nil, "GET_ITEM_INFO_RECEIVED")
        assert.equals(1, #h.opened)
        assert.is_nil(h.raid.bags.pending.one)
    end)

    it("does not apply late manual-copy evidence to a different identical copy", function()
        local h = setupRaid()
        h.items[2] = "raid"
        h.event(nil, "BAG_UPDATE_DELAYED")
        h.raid.review("raid")
        h.signal(1)
        h.items[3] = "other"
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(1, #h.opened)
        assert.equals(link, h.raid.bags.pending.other)
        h.now = 131
        h.items[4] = "later"
        h.signal(1)
        assert.equals(2, #h.opened)
        assert.is_truthy(h.raid.session.lootIdsByItemGUID.later)
    end)

    it("does not use a delayed group signal after dismissing an identical arrival", function()
        local h = setupRaid()
        h.items[2], h.items[3] = "one", "two"
        h.event(nil, "BAG_UPDATE_DELAYED")
        h.raid.dismiss("one")
        h.signal(2)
        h.items[4] = "three"
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(0, #h.opened)
        assert.is_nil(h.raid.bags.pending.one)
        assert.equals(link, h.raid.bags.pending.two)
        assert.equals(link, h.raid.bags.pending.three)
    end)

    it("ignores stale views after revocation and preserves fresh rows across delayed resets", function()
        local h = setupRaid()
        h.raid.isLead = function() return false end
        local row = table.concat({"VIEW", "lead-1-2", 1, "plate", "proposed",
            link, "Bob-Realm", "need", 38, 0, "Bob-Realm Need 38"}, "\t")
        local function receive(message)
            h.receive("", "1\t" .. message, "WHISPER", "Alice")
        end
        receive(row .. "\t1")
        receive("DROP\tlead-1-2\t2")
        receive(row .. "\t1")
        assert.equals(0, #h.raid.remote)
        receive(row .. "\t4")
        receive("RESET\t3")
        assert.equals(1, #h.raid.remote)
        receive("RESET\t5")
        receive(row .. "\t4")
        assert.equals(0, #h.raid.remote)
    end)

    it("opens a reviewed bound trade with the winner and leaves placement manual", function()
        local h = setupRaid()
        h.bound, h.items[2] = true, "one"
        h.signal(1)
        h.raid.review("one")
        local s = h.raid.session
        local loot = s.lootsById[h.opened[1].id]
        s:vote(loot.id, 1, "peer", "need")
        h.now = 130
        h.tick()
        h.raid.allocate()
        local env, unit, notice = h.env
        local guid = env.UnitGUID
        env.UnitGUID = function(id) return id == "NPC" and "peer" or guid(id) end
        env.InCombatLockdown = function() return false end
        env.UnitIsConnected = function() return true end
        env.CheckInteractDistance = function() return true end
        env.InitiateTrade = function(target) unit = target end
        env.print = function(line) notice = line end
        env.C_Container.PickupContainerItem = function() error("Unexpected automatic placement") end
        assert.is_true(h.raid.trade(loot))
        assert.equals("raid2", unit)
        h.event(nil, "TRADE_SHOW")
        assert.matches("Bob%-Realm", notice)
        assert.matches("slot 2", notice)
        h.event(nil, "TRADE_CLOSED")
        assert.equals("pending_delivery", loot.status)
        assert.equals(0, #h.db.history)
    end)

    it("keeps unmatched transfers for review until explicitly resolved", function()
        local h = setupRaid()
        h.items[2], h.items[3] = "one", "two"
        h.event(nil, "BAG_UPDATE_DELAYED")
        h.now = 140
        h.signal(1)
        local r = h.raid
        assert.is_nil(r.bags.pending.baseline)
        assert.equals(link, r.bags.pending.one)
        r.toggle()
        assert.is_false(r.ended)
        r.dismiss("two")
        r.review("one")
        assert.equals(1, #h.opened)
        assert.is_nil(next(r.bags.pending))
        h.now = 170
        h.tick()
        r.toggle()
        assert.is_true(r.ended)
    end)

    it("fits six simultaneous rolls and a sync wave into a throttled raid queue", function()
        local h = setupRaid()
        local env = h.env
        env.UnitGUID = function(unit)
            if unit == "player" or unit == "raid1" then return "lead" end
            return "Player-1234-000000" .. unit:sub(5)
        end
        env.UnitFullName = function(unit) return unit, "Realm" end
        env.UnitIsGroupLeader = function(unit) return unit == "player" or unit == "raid1" end
        env.GetNumGroupMembers = function() return 40 end
        env.LE_PARTY_CATEGORY_INSTANCE = 2
        env.IsInGroup = function(category) return category == 2 end
        h.event(nil, "GROUP_ROSTER_UPDATE")
        h.messages = {}
        local s = h.raid.session
        for i = 1, 6 do s:addLoot("copy" .. i, link .. string.rep("a", 145), h.raid.roster) end
        h.tick()
        for i = 2, 40 do h.receive("KomparaLoot", "1\tSYNC", "WHISPER", "raid" .. i .. "-Realm") end
        h.tick()
        local elapsed, count = 0, 0
        for _, msg in ipairs(h.messages) do
            local reset = msg[2]:match("^1\tRESET\t(%d+)$")
            if reset then h.receive("", "1\tSEEN\tRESET\t" .. reset, "WHISPER", msg[1]) end
            local bytes = #msg[2]
            elapsed = elapsed + (bytes + math.ceil(bytes / 240) * 40) / 800
            if msg[2]:find("OPEN") then
                count = count + 1
                assert.equals("INSTANCE_CHAT", msg[3])
                assert.is_true(elapsed < 30)
            end
        end
        assert.equals(12, count)
        h.now = 130
        h.messages = {}
        h.tick()
        assert.equals(0, #h.messages)
    end)

    it("accepts a raid announcement only for a listed recipient from the leader", function()
        local h = setupRaid()
        local body = table.concat({"1", "OPEN", "s", "s-1", 1, 130, "any", link}, "\t")
        h.receive("", body .. "\tpeer,leader", "RAID", "Alice")
        h.receive("", body .. "\tlead", "RAID", "Bob")
        assert.equals(0, #h.opened)
        h.receive("", body .. "\tpeer,lead", "RAID", "Alice")
        assert.equals(1, #h.opened)
    end)

    it("recounts identical arrivals when a previously missing link loads", function()
        local h = setupRaid()
        local container = h.env.C_Container
        local info = container.GetContainerItemInfo
        container.GetContainerItemInfo = function(bag, slot)
            if slot == 2 then return {stackCount = 1} end
            return info(bag, slot)
        end
        h.items[2] = "one"
        h.event(nil, "BAG_UPDATE_DELAYED")
        h.signal(1)
        h.items[3] = "two"
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(0, #h.opened)
        container.GetContainerItemInfo = info
        h.event(nil, "GET_ITEM_INFO_RECEIVED")
        assert.equals(0, #h.opened)
        assert.equals(link, h.raid.bags.pending.one)
        assert.equals(link, h.raid.bags.pending.two)
        h.signal(1)
        assert.equals(2, #h.opened)
    end)

    it("quarantines matching signals for 30 seconds from dismissal even after arrival expiry", function()
        local h = setupRaid()
        h.items[2] = "one"
        h.event(nil, "BAG_UPDATE_DELAYED")
        h.now = 131
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.is_nil(h.raid.bags.arrivals.one)
        h.raid.dismiss("one")
        h.now = 160
        h.signal(1)
        h.items[3] = "two"
        h.event(nil, "BAG_UPDATE_DELAYED")
        assert.equals(0, #h.opened)
        assert.equals(link, h.raid.bags.pending.two)
    end)

    it("retries a lost reset after a lost revocation until the correct acknowledgement", function()
        local h = setupRaid()
        h.items[2] = "one"
        h.signal(1)
        h.receive("", "1\tSYNC", "WHISPER", "Bob")
        local old = h.messages[#h.messages][2]:match("(%d+)$")
        h.raid.delegate("other", "Bob-Realm")
        h.raid.delegate("other")
        assert.matches("DROP", h.messages[#h.messages][2])
        h.now = 101
        h.receive("", "1\tSYNC", "WHISPER", "Bob")
        local reset = h.messages[#h.messages][2]
        assert.matches("RESET", reset)
        h.receive("", "1\tSEEN\tRESET\t" .. old, "WHISPER", "Bob")
        h.messages = {}
        h.now = 150
        h.tick()
        assert.equals(reset, h.messages[1][2])
        h.receive("", "1\tSEEN\tRESET\t" .. reset:match("(%d+)$"), "WHISPER", "Bob")
        h.now = 160
        h.tick()
        assert.equals(1, #h.messages)
    end)

    it("retries missing view rows and stops after acknowledgement", function()
        local h = setupRaid()
        h.receive("", "1\tSYNC", "WHISPER", "Bob")
        local reset = h.messages[#h.messages][2]:match("^1\tRESET\t(%d+)$")
        h.receive("", "1\tSEEN\tRESET\t" .. reset, "WHISPER", "Bob")
        h.raid.delegate("other", "Bob-Realm")
        h.items[2] = "one"
        h.signal(1)
        local view = h.messages[#h.messages][2]
        assert.matches("VIEW", view)
        h.messages = {}
        h.now = 110
        h.tick()
        assert.equals(view, h.messages[1][2])
        local token = view:match("(%d+)$")
        h.receive("", "1\tSEEN\t" .. h.opened[1].id .. "\t" .. token, "WHISPER", "Bob")
        h.now = 120
        h.tick()
        assert.equals(1, #h.messages)
    end)

    it("settles only the owner's pending copy after raid dissolution", function()
        local h = setupRaid()
        local loot = awarded(h)
        h.env.IsInRaid = function() return false end
        h.event(nil, "GROUP_ROSTER_UPDATE")
        h.items[2] = nil
        assert.is_false(h.raid.trade(loot))
        assert.is_true(h.raid.finish(loot, true))
        assert.is_false(h.raid.finish(loot, true))
        assert.equals(1, #h.db.history)
    end)

    local function persisted(value)
        if type(value) == "function" then return nil end
        if type(value) ~= "table" then return value end
        local copy = {}
        for key, child in pairs(value) do copy[key] = persisted(child) end
        return copy
    end

    local function reload(h)
        local addon = { db = persisted(h.db), RollUI = h.addon.RollUI, L = h.addon.L }
        for _, module in ipairs({ "State", "RaidLoot", "Raid", "Management" }) do
            loadIn(h.env, "Modules/" .. module .. ".lua", addon)
        end
        h.addon, h.raid, h.db, h.opened = addon, addon.Raid, addon.db, {}
        h.event(nil, "PLAYER_LOGIN")
        return addon.Raid.session
    end

    it("restores a tiebreak, expires a separate roll and preserves history exactly once", function()
        local h = setupRaid()
        local first = awarded(h)
        h.items[2] = nil
        h.raid.finish(first, true)
        local s = h.raid.session
        s.random = function() return 55 end
        local eligible = { lead = "Alice-Realm", third = "Carol-Realm" }
        local tie = s:addLoot("second", link, eligible)
        s:vote(tie.id, 1, "lead", "need")
        s:vote(tie.id, 1, "third", "need")
        h.now = 160
        h.tick()
        h.raid.allocate()
        assert.equals(2, tie.attempt)
        local expired = s:addLoot("third", link, eligible)
        expired.deadline = 165
        h.now = 170
        s = reload(h)
        assert.equals("no_winner", s.lootsById[expired.id].status)
        assert.equals(1, #h.opened)
        assert.equals("need", h.opened[1].kind)
        h.opened[1].vote("need")
        h.now = 190
        h.tick()
        assert.equals("lead", s.lootsById[tie.id].winner.guid)
        assert.is_false(h.raid.finish(s.lootsById[first.id], true))
        assert.equals(1, #h.db.history)
        assert.equals("copy", h.db.history[1].itemGUID)
    end)

    it("navigates the French panel and requires a second click before recording a delivery", function()
        local h = setupRaid()
        local loot = awarded(h)
        local env, a = h.env, h.addon
        env.GetLocale = function() return "frFR" end
        loadIn(env, "Locales/frFR.lua", a)
        env.SlashCmdList, env.date = {}, function() return "1970-01-01 00:02" end
        local frames = {}
        local function noop() end
        local function frame()
            local f = { shown = true, text = "", scripts = {} }
            function f:SetText(text) self.text = text end
            function f:SetScript(key, fn) self.scripts[key] = fn end
            function f:Hide() self.shown = false end
            function f:Show() self.shown = true end
            function f:SetShown(value) self.shown = value end
            function f:IsShown() return self.shown end
            function f:GetWidth() return 540 end
            f.CreateTexture, f.CreateFontString = frame, frame
            f.GetNormalTexture, f.GetDisabledTexture, f.GetHighlightTexture = frame, frame, frame
            table.insert(frames, f)
            return setmetatable(f, { __index = function() return noop end })
        end
        env.CreateFrame = frame
        local function click(title)
            for _, f in ipairs(frames) do
                if f.shown and f.text == title and f.scripts.OnClick then return f.scripts.OnClick() end
            end
            error("Button missing: " .. title)
        end
        loadIn(env, "Modules/RollUI.lua", a)
        env.SlashCmdList.KOMPARALOOT()
        h.receive("", "1\tSYNC", "WHISPER", "Bob")
        h.raid.delegate("cloth", "Bob-Realm")
        env.GetNumGroupMembers = function() return 1 end
        h.event(nil, "GROUP_ROSTER_UPDATE")
        click("Délégation")
        local absent
        for _, f in ipairs(frames) do
            if f.text:find(a.L.absent, 1, true) then absent = true end
        end
        assert.is_true(absent)
        click("Appliquer")
        assert.is_nil(h.raid.session.delegates.cloth)
        env.IsInRaid = function() return false end
        h.event(nil, "GROUP_ROSTER_UPDATE")
        click("Butin")
        h.items[2] = nil
        click("Marquer remis")
        assert.equals("pending_delivery", loot.status)
        click("Marquer remis")
        click("Historique")
        assert.equals("delivered", loot.status)
        for _, f in ipairs(frames) do
            if f.text:find("Bob%-Realm — Besoin") and f.text:find("1970") then return end
        end
        error("Missing history entry")
    end)
end)
