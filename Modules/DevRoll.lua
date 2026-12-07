local _, addon = ...

local messages = {
    item = "Test loot",
    active = "A test is already running. Use /kltest stop to reset it.",
    usage = "/kltest, /kltest lot [2-40], /kltest calculer, /kltest relancer <number>, /kltest stop",
    recorded = "Vote recorded: %s",
    winner = "%s wins %s (%s, %d/100).",
    noWinner = "Test roll closed without a winner.",
    need = "Need",
    greed = "Greed",
    pass = "Pass",
}

if GetLocale() == "frFR" then
    messages = {
        item = "Butin de test",
        active = "Un test est déjà en cours. Utilise /kltest stop pour le réinitialiser.",
        usage = "/kltest, /kltest lot [2-40], /kltest calculer, /kltest relancer <numéro>, /kltest stop",
        recorded = "Vote enregistré : %s",
        winner = "%s gagne %s (%s, %d/100).",
        noWinner = "Roll de test clos sans gagnant.",
        need = "Besoin",
        greed = "Cupidité",
        pass = "Passer",
    }
end

local french = GetLocale() == "frFR"
local active
local playerGUID = "dev-player"
local choices = { need = true, greed = true, pass = true }
local ui = addon.RollUI
local demoItems = { 6948, 19019, 6948, 17182, 17063 }

local function report(message)
    print("[KomparaLoot TEST] " .. message)
end

local function vote(kind, loot, attempt)
    if not active or active.session.lootsById[loot.id] ~= loot then return false end
    local recorded = active.session:vote(loot.id, attempt, playerGUID, kind)
    if not recorded then return false end
    ui.close(loot.id)
    report(messages.recorded:format(messages[recorded.kind]))
    return true
end

local function open(loot, index)
    local attempt = loot.attempt
    ui.open({
        id = loot.id,
        deadline = loot.deadline,
        kind = loot.tie and loot.tie.kind or "any",
        link = loot.itemLink,
        label = active.isBatch and (("%s  #%d"):format(loot.itemLink, index)) or nil,
        vote = function(kind) vote(kind, loot, attempt) end,
    })
end

local function showResults(run)
    for index, loot in ipairs(run.loots) do
        local winner = loot.winner
        if winner then
            report(("#%d " .. messages.winner):format(index, winner.name, loot.itemLink,
                messages[winner.kind], winner.score))
        elseif loot.status == "no_winner" then
            report(("#%d %s — %s"):format(index, loot.itemLink, messages.noWinner))
        end
    end
end

local function stop(run)
    run.ticker:Cancel()
    for _, loot in ipairs(run.loots) do ui.close(loot.id) end
    active = nil
end

local function tick(run)
    for _, loot in ipairs(run.loots) do
        if run.session:closeRoll(loot.id, loot.attempt) then ui.close(loot.id) end
    end
    local calculating = run.session.allocatingBatchId ~= nil
    for index, loot in ipairs(run.loots) do
        if loot.status == "rolling" and loot.tie and run.ties[index] ~= loot.attempt then
            run.ties[index] = loot.attempt
            local score = 0
            for guid in pairs(loot.eligibleByGUID) do
                if guid ~= playerGUID then
                    score = score + 1
                    run.forcedScore = score
                    run.session:vote(loot.id, loot.attempt, guid, loot.tie.kind)
                end
            end
            run.forcedScore = nil
            if loot.eligibleByGUID[playerGUID] then open(loot, index) end
            report((french and "Départage sur le loot #%d." or "Tiebreak for loot #%d."):format(index))
        end
    end
    if not run.isBatch and run.session:canAllocate() then
        run.session:allocate()
        showResults(run)
        stop(run)
    elseif run.calculating and not calculating then
        run.calculating = false
        showResults(run)
    elseif run.isBatch and run.session:canAllocate() and not run.ready then
        run.ready = true
        report(french and "Rolls clos. Tape /kltest calculer." or "Rolls closed. Type /kltest calculer.")
    end
end

local function start(count)
    if active then
        report(messages.active)
        return
    end

    local run = { isBatch = count > 1, loots = {}, ties = {}, players = { [playerGUID] = UnitName("player") } }
    run.session = addon.State.new("dev", playerGUID, GetServerTime, function(lo, hi)
        return run.forcedScore or math.random(lo, hi)
    end)
    if run.isBatch then
        for i = 1, 39 do run.players["bot-" .. i] = ("Raid-%02d"):format(i) end
    end
    active = run
    for i = 1, count do
        local itemID = demoItems[(i - 1) % #demoItems + 1]
        local _, itemLink = C_Item.GetItemInfo(itemID)
        itemLink = itemLink or ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(itemID, messages.item)
        local loot = run.session:addLoot("dev-item-" .. i, itemLink, run.players)
        run.loots[i] = loot
        if i == 1 and run.isBatch then
            run.session:vote(loot.id, loot.attempt, "bot-1", "need")
        elseif i == 2 then
            run.forcedScore = 100
            run.session:vote(loot.id, loot.attempt, "bot-2", "need")
            run.session:vote(loot.id, loot.attempt, "bot-3", "need")
            run.forcedScore = nil
        elseif i > 3 then
            for j = 1, 39 do
                local offset = (j + i) % 7
                if offset < 3 then
                    run.session:vote(loot.id, loot.attempt, "bot-" .. j, offset == 0 and "need" or "greed")
                end
            end
        end
        open(loot, i)
    end
    if run.isBatch then
        report((french and "40 joueurs, %d loots. Utilise > pour changer de loot." or
            "40 players, %d drops. Use > to switch between drops."):format(count))
    end
    run.ticker = C_Timer.NewTicker(1, function() tick(run) end)
end

SLASH_KOMPARALOOTDEVROLL1 = "/kltest"
SlashCmdList.KOMPARALOOTDEVROLL = function(input)
    local choice = input:match("^%s*(.-)%s*$"):lower()
    if choice == "" then
        start(1)
    elseif choice == "lot" then
        start(8)
    elseif choice == "stop" and active then
        stop(active)
    elseif choice == "calculer" and active and active.isBatch then
        tick(active)
        if active and active.session:allocate() then
            active.ready = false
            active.calculating = true
            tick(active)
        else
            report(french and "Aucun lot prêt à calculer." or "No batch is ready for allocation.")
        end
    elseif active and not active.isBatch and choices[choice] and vote(choice, active.loots[1], 1) then
        return
    else
        local count = tonumber(choice:match("^lot%s+(%d+)$"))
        local index = tonumber(choice:match("^relancer%s+(%d+)$"))
        if count and count >= 2 and count <= 40 then
            start(count)
        elseif index and active and active.isBatch and active.loots[index]
            and active.session:relaunch(active.loots[index].id, active.players) then
            active.ready = false
            open(active.loots[index], index)
        else
            report(messages.usage)
        end
    end
end
