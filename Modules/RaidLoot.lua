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
    return { seen = seen, signals = {}, arrivals = {}, pending = {} }
end

local function identity(link)
    return link and link:match("|H(item:[^|]+)|h")
end

function Bags.signal(bags, link, quantity)
    local key = identity(link)
    if key and quantity and quantity > 0 then
        table.insert(bags.signals, { key = key, count = quantity, time = GetServerTime() })
    end
end

-- Only unbound, freely tradeable equipment is confirmed automatically.
-- A soulbound trade timer alone cannot identify allowed recipients.
local function tradeable(item)
    if not item or item.count ~= 1 or not item.link then return false end
    local _, _, _, _, _, _, _, _, equip, _, _, _, _, bind = C_Item.GetItemInfo(item.link)
    return equip and equip ~= "" and (bind == 0 or bind == 2)
        and not C_Item.IsBound(item.loc)
end

function Bags.canRelaunch(guid)
    return tradeable(scan()[guid])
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
    local quantities = {}
    for i = #bags.signals, 1, -1 do
        local signal = bags.signals[i]
        if now - signal.time > 30 then
            table.remove(bags.signals, i)
        else
            quantities[signal.key] = (quantities[signal.key] or 0) + signal.count
        end
    end
    local matches = {}
    for guid, time in pairs(bags.arrivals) do
        local item = items[guid]
        if now - time > 30 then
            bags.arrivals[guid] = nil
        elseif item and item.count == 1 then
            local key = identity(item.link)
            if key and quantities[key] then
                matches[key] = matches[key] or {}
                table.insert(matches[key], guid)
            end
        end
    end
    for key, guids in pairs(matches) do
        -- Wait for equal quantities: picking one of two identical arrivals is ambiguous.
        if #guids == quantities[key] then
            for _, guid in ipairs(guids) do
                bags.pending[guid] = items[guid].link
                bags.arrivals[guid] = nil
            end
            for i = #bags.signals, 1, -1 do
                if bags.signals[i].key == key then table.remove(bags.signals, i) end
            end
        end
    end
    for guid in pairs(bags.pending) do
        if not items[guid] then
            bags.pending[guid] = nil
        elseif tradeable(items[guid]) and accept(guid, items[guid].link) then
            bags.pending[guid] = nil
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
