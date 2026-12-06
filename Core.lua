local addonName, addon = ...

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, _, loadedAddonName)
    if loadedAddonName ~= addonName then
        return
    end

    KomparaLootDB = KomparaLootDB or {}
    addon.db = KomparaLootDB
    self:UnregisterEvent("ADDON_LOADED")
end)
