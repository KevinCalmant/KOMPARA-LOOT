local _, addon = ...

addon.L.ADDON_DESCRIPTION = "Raid loot management"
local L = addon.L
L.need, L.greed, L.pass = "Need", "Greed", "Pass"
L.start, L.stop = "Start session", "End session"
L.calculate, L.retry = "Allocate batch", "Reroll"
L.empty, L.pending = "No loot", "Trade eligibility pending:"
L.rolling, L.waiting = "Rolling", "Awaiting allocation"
L.pending_delivery, L.no_winner = "Pending delivery", "No winner"
L.proposed, L.delivered, L.cancelled = "Awaiting confirmation", "Handed off", "Cancelled"
L.cloth, L.leather, L.mail, L.plate = "Cloth", "Leather", "Mail", "Plate"
L.trinket, L.weapon, L.other = "Trinkets", "Weapons", "Other"
L.confirm, L.trade, L.done, L.cancel = "Confirm award", "Trade with ", "Mark handed off", "Cancel award"
L.log, L.admin, L.loot = "History", "Delegation", "Loot"
L.leader, L.assign = "Raid leader", "Apply"
L.manager = "Current manager"
L.verify = "Verify delivery to the winner, then click again."
L.sure = "Click again to permanently cancel this award."
L.unavailable = "Action unavailable. Check your bags, target and distance."
L.finishFirst = "Finish rolls, awards and handoffs before ending the session."
L.check = "Review"
L.allow = "Eligibility verified"
L.warning = "Check that this item can be traded to all participating guild members."
L.results = "Results"
L.sim = {
    title = "SIMULATION    •    20 players    •    6 items",
    items = { "Dawn ring", "Dawn ring", "Helm", "Robe", "Trinket", "Cloak" },
    start = "The raid has voted. Roll on the cloak or let the timer expire.",
    closed = "Time is up. Everyone passed on the trinket. The rings are separate copies.",
    tie = "Léa wins the uncontested helm. Max gets the first ring. Two players tie at 88 on the robe.",
    rerolled = "Only Nora and Milo reroll. Nora wins with 92. The trinket has no winner.",
    retry = "The trinket is reopened. Iris rolls 67 for Greed.",
    assigned = "Second batch allocated. Managers still have to confirm the robe and helm.",
    confirmed = "%s confirms the award for item #%d.",
    interrupted = "Trade interrupted for ring #1. Delivery is pending. No history entry was created.",
    cancelled = "Trinket award cancelled. Remaining deliveries are pending.",
    delivered = "Item #%d handed to %s. One entry for this copy.",
    step = "Next step", auto = "Autoplay", pause = "Pause", reset = "Restart",
    log = "Simulated deliveries", exit = "Exit", you = "You", tieLabel = "Tiebreak",
}
L.sim.takeover, L.sim.interrupt = "Take over", "Interrupt"
L.sim.waiting = "Trade interrupted for item #%d. Retry or cancel its award."
L.sim.skip = "Award cancelled for item #%d. No delivery recorded for this copy."
L.sim.complete = "Simulation complete. Only confirmed deliveries appear below. No data was saved."
