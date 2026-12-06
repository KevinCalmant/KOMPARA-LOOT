local mocks = {}

function mocks.install(locale)
    local frame = {}

    function frame:RegisterEvent(event)
        self.event = event
    end

    function frame:UnregisterEvent(event)
        if self.event == event then
            self.event = nil
        end
    end

    function frame:SetScript(scriptName, handler)
        self[scriptName] = handler
    end

    function frame:FireEvent(event, ...)
        if self.event == event then
            self:OnEvent(event, ...)
        end
    end

    _G.CreateFrame = function()
        return frame
    end
    _G.GetLocale = function()
        return locale
    end
    _G.KomparaLootDB = nil

    return frame
end

return mocks
