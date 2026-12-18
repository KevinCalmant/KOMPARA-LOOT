local function loadSim(locale)
    local env = setmetatable({ GetLocale = function() return locale end,
        SlashCmdList = { KOMPARALOOT = function() end } }, { __index = _G })
    local addon = { L = {} }
    for _, path in ipairs({ "Locales/enUS", "Locales/frFR", "Modules/State", "Modules/Simulator" }) do
        local chunk
        if setfenv then
            chunk = assert(loadfile(path .. ".lua"))
            setfenv(chunk, env)
        else
            chunk = assert(loadfile(path .. ".lua", "t", env))
        end
        chunk("KomparaLoot", addon)
    end
    return addon, env
end

describe("solo raid simulation", function()
    it("uses independent copies, restricted ties and delegated confirmations", function()
        local addon = loadSim("frFR")
        local sim = addon.Simulator.new()
        local items = sim.items
        assert.equals(20, #sim.players)
        assert.equals(items[1].itemLink, items[2].itemLink)
        assert.not_equals(items[1].itemGUID, items[2].itemGUID)
        sim:advance()
        assert.equals("no_winner", items[5].status)
        sim:advance()
        assert.equals("Max", items[1].winner.name)
        assert.equals("Léa", items[2].winner.name)
        assert.same({ [3] = "Nora", [4] = "Milo" }, items[4].eligibleByGUID)
        sim:advance()
        assert.equals("Nora", items[4].winner.name)
        assert.equals("proposed", items[4].status)
        sim:advance()
        assert.equals(2, items[5].attempt)
        sim:advance()
        sim:advance()
        assert.equals("pending_delivery", items[4].status)
        assert.equals("proposed", items[3].status)
        sim:advance()
        sim:advance()
        assert.equals("pending_delivery", items[1].status)
        assert.equals(0, #sim.history)
        sim:advance()
        assert.equals("cancelled", items[5].status)
        for _ = 1, 8 do sim:advance() end
        assert.is_true(sim.done)
        assert.equals(5, #sim.history)
        assert.equals("Noé", items[6].winner.name)
        assert.not_equals(sim.history[1].itemGUID, sim.history[2].itemGUID)
    end)

    it("isolates sessions and accepts the first choice only", function()
        local addon = loadSim("enUS")
        local sim, other = addon.Simulator.new(), addon.Simulator.new()
        sim:vote("need")
        sim:vote("pass")
        for _ = 1, 15 do sim:advance() end
        assert.equals("You", sim.history[5].name)
        assert.equals("need", sim.history[5].kind)
        assert.equals(0, #other.history)
        assert.equals("rolling", other.items[6].status)
        assert.is_nil(other.items[6].votesByGUID[20])
    end)

    it("allows takeover, repeated interruptions and cancellation of one copy", function()
        local sim = loadSim("frFR").Simulator.new()
        for _ = 1, 5 do sim:advance() end
        sim:advance("takeover")
        assert.matches("Toi", sim.message)
        for _ = 1, 3 do sim:advance() end
        sim:advance("interrupt")
        sim:advance("interrupt")
        assert.equals(1, sim:nextDelivery())
        assert.equals(0, #sim.history)
        sim:advance("cancel")
        sim:advance("done")
        assert.equals("cancelled", sim.items[1].status)
        assert.equals("delivered", sim.items[2].status)
        assert.equals(1, #sim.history)
    end)

    it("runs the slash command, playback, reset and exit without any raid APIs", function()
        local a, env = loadSim("frFR")
        local objects = {}
        local function widget()
            local w = { shown = true, scripts = {}, text = "" }
            function w:SetScript(key, fn) self.scripts[key] = fn end
            function w:SetText(value) self.text = value end
            function w:SetShown(v) self.shown = v end
            function w:SetEnabled(v) self.enabled = v end
            function w:Show() self.shown = true end
            function w:Hide() self.shown = false; self.scripts.OnHide() end
            w.CreateFontString = widget
            table.insert(objects, w)
            return setmetatable(w, { __index = function() return function() end end })
        end
        env.CreateFrame = widget
        local function click(title)
            for _, w in ipairs(objects) do
                if w.shown and w.enabled ~= false and w.text == title and w.scripts.OnClick then
                    return w.scripts.OnClick()
                end
            end
            error("Missing control " .. title)
        end
        local db = { history = { "real" } }
        a.db = db
        env.SlashCmdList.KOMPARALOOT("simulate")
        local panel = objects[1]
        click("Besoin")
        click("Lecture auto")
        for _ = 1, 15 do panel.scripts.OnUpdate(panel, 3) end
        local found = false
        for _, w in ipairs(objects) do
            if w.text:find("#6 Toi") then found = true end
        end
        assert.is_true(found)
        click("Recommencer")
        click("Passer")
        click("Étape suivante")
        click("Quitter")
        assert.is_false(panel.shown)
        assert.same({ history = { "real" } }, db)
    end)
end)
