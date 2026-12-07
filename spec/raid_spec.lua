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
                function comm:SendCommMessage(_, body, _, target)
                    table.insert(h.messages, { target, body })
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
        for _, module in ipairs({ "State", "RaidLoot", "Raid" }) do
            loadIn(env, "Modules/" .. module .. ".lua", addon)
        end
        h.event(nil, "PLAYER_LOGIN")
        h.items[1] = "baseline"
        addon.Raid.toggle()
        h.raid = addon.Raid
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
end)
