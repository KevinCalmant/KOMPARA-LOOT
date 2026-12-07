local _, addon = ...

addon.L.ADDON_DESCRIPTION = "Raid loot management"
local L = addon.L
L.need, L.greed, L.pass = "Need", "Greed", "Pass"
L.start, L.stop = "Start session", "End session"
L.calculate, L.retry = "Allocate batch", "Reroll"
L.empty, L.pending = "No loot", "Trade eligibility pending:"
L.rolling, L.waiting = "Rolling", "Awaiting allocation"
L.pending_delivery, L.no_winner = "Pending delivery", "No winner"
L.finishFirst = "KomparaLoot: finish the rolls and allocate the batch before ending the session."
