local _, addon = ...
local Bags = {}
addon.Bags = Bags

local function scan()
    local items = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
                local guid = C_Item.GetItemGUID(loc)
                if guid then
                    items[guid] = { link = info.hyperlink, count = info.stackCount, loc = loc, bag = bag, slot = slot, locked = info.isLocked }
                end
            end
        end
    end
    return items
end

function Bags.start()
    local seen = {}
    for guid in pairs(scan()) do seen[guid] = true end
    return { seen = seen, signals = {}, arrivals = {}, pending = {}, manual = {} }
end

local function identity(link)
    return link and link:match("|H(item:[^|]+)|h")
end

function Bags.signal(bags, link, quantity)
    local key = identity(link)
    local now = GetServerTime()
    if bags.holdUntil and (now <= (bags.holdUntil[key] or 0) or now <= (bags.holdUntil.any or 0)) then return end
    if key and quantity and quantity > 0 then
        table.insert(bags.signals, { key = key, count = quantity, time = GetServerTime() })
    end
end

-- Only unbound, freely tradeable equipment is confirmed automatically.
-- A soulbound trade timer alone cannot identify allowed recipients.
function Bags.tradeable(item)
    if not item or item.locked or item.count ~= 1 or not item.link then return false end
    local _, _, _, _, _, _, _, _, equip, _, _, _, _, bind = C_Item.GetItemInfo(item.link)
    return equip and equip ~= "" and (bind == 0 or bind == 2)
        and C_Item.IsBound(item.loc) == false
end

function Bags.equipment(item)
    if not item or item.count ~= 1 then return false end
    if not identity(item.link) then return nil end
    local equip = select(9, C_Item.GetItemInfo(item.link))
    return equip and equip ~= ""
end

function Bags.dismiss(bags, guid)
    -- An ambiguous encounter signal must not authorize another identical
    -- arrival after one copy was selected or explicitly excluded by hand.
    if bags.manual[guid] then
        local key = identity(bags.pending[guid])
        -- Review may happen after the original arrival window has expired.
        bags.holdUntil = bags.holdUntil or {}
        bags.holdUntil[key or "any"] = GetServerTime() + 30
        for i = #bags.signals, 1, -1 do
            if not key or bags.signals[i].key == key then table.remove(bags.signals, i) end
        end
    end
    bags.pending[guid], bags.arrivals[guid] = nil, nil
    bags.manual[guid] = nil
end

function Bags.update(bags, accept)
    local now = GetServerTime()
    local items = scan()
    for guid in pairs(items) do
        if not bags.seen[guid] then
            bags.arrivals[guid] = now
            bags.seen[guid] = true
        end
    end
    local expired = {}
    local matches, unresolved = {}, {}
    for guid, time in pairs(bags.arrivals) do
        local item = items[guid]
        local equipment = Bags.equipment(item)
        if equipment ~= false then
            -- Manual review remains available after encounter evidence expires.
            bags.pending[guid], bags.manual[guid] = item.link or addon.L.loading, true
        elseif item then
            bags.pending[guid], bags.manual[guid] = nil, nil
        end
        if equipment == nil or (not item and bags.pending[guid]) then
            -- Without a link this GUID could belong to any active signal.
            unresolved[identity(bags.pending[guid]) or "any"] = true
        elseif now - time > 30 then
            -- Evidence received during the expired copy's matching window
            -- could still be active for a more recent, identical copy.
            local key = identity(bags.pending[guid])
            if key then expired[key] = math.max(expired[key] or 0, time + 30) end
            bags.arrivals[guid] = nil
        elseif equipment then
            local key = identity(item.link)
            if key then
                matches[key] = matches[key] or {}
                table.insert(matches[key], guid)
            end
        end
    end
    local quantities = {}
    for i = #bags.signals, 1, -1 do
        local signal = bags.signals[i]
        if now - signal.time > 30 or signal.time <= (expired[signal.key] or -1) then
            table.remove(bags.signals, i)
        else
            quantities[signal.key] = (quantities[signal.key] or 0) + signal.count
        end
    end
    for key, guids in pairs(matches) do
        -- Wait for equal quantities: picking one of two identical arrivals is ambiguous.
        if not unresolved.any and not unresolved[key] and #guids == quantities[key] then
            for _, guid in ipairs(guids) do
                bags.pending[guid], bags.manual[guid] = items[guid].link, nil
                bags.arrivals[guid] = nil
            end
            for i = #bags.signals, 1, -1 do
                if bags.signals[i].key == key then table.remove(bags.signals, i) end
            end
        end
    end
    for guid in pairs(bags.pending) do
        if not bags.manual[guid] and Bags.tradeable(items[guid]) and accept(guid, items[guid].link) then
            Bags.dismiss(bags, guid)
        end
    end
end

function Bags.category(link)
    local _, _, _, _, _, _, _, _, equip, _, _, class, sub = C_Item.GetItemInfo(link)
    if equip == "INVTYPE_TRINKET" then return "trinket" end
    if class == 2 then return "weapon" end
    if class == 4 and equip ~= "INVTYPE_CLOAK" then
        return ({ "cloth", "leather", "mail", "plate" })[sub] or "other"
    end
    return "other"
end

function Bags.find(guid)
    return scan()[guid]
end
