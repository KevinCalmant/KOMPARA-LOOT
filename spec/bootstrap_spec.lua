local wow = require("spec.helpers.wow_mocks")
local addonName = "KomparaLoot"

local function loadAddon(locale)
    local frame = wow.install(locale)
    local addon = {}
    for _, path in ipairs({ "init.lua", "Locales/enUS.lua", "Locales/frFR.lua", "Core.lua" }) do
        assert(loadfile(path))(addonName, addon)
    end
    return addon, frame
end

describe("KomparaLoot bootstrap", function()
    after_each(function()
        _G.CreateFrame = nil
        _G.GetLocale = nil
        _G.KomparaLootDB = nil
    end)

    it("initializes the database only when KomparaLoot loads", function()
        local addon, frame = loadAddon("enUS")

        frame:FireEvent("ADDON_LOADED", "OtherAddon")
        assert.is_nil(addon.db)
        assert.is_nil(_G.KomparaLootDB)

        frame:FireEvent("ADDON_LOADED", addonName)
        assert.same({}, _G.KomparaLootDB)
        assert.is_true(rawequal(_G.KomparaLootDB, addon.db))
        assert.is_nil(frame.event)
    end)

    it("reuses the table restored by WoW", function()
        local addon, frame = loadAddon("enUS")
        local saved = { existing = true }
        _G.KomparaLootDB = saved

        frame:FireEvent("ADDON_LOADED", addonName)
        assert.is_true(rawequal(saved, addon.db))
        assert.is_true(addon.db.existing)
    end)

    it("falls back to English for other locales", function()
        local addon = loadAddon("deDE")
        assert.equals("Raid loot management", addon.L.ADDON_DESCRIPTION)
    end)

    it("applies French on frFR", function()
        local addon = loadAddon("frFR")
        assert.equals("Gestion du butin de raid", addon.L.ADDON_DESCRIPTION)
    end)
end)
