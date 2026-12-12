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
        h.items[2], h.items[5] = "another", "copy"
        h.event(nil, "TRADE_SHOW")
        assert.equals(5, slot)
        assert.equals(1, placed)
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
        click("Délégation")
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
