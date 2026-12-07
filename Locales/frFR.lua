local _, addon = ...

if GetLocale() ~= "frFR" then
    return
end

addon.L.ADDON_DESCRIPTION = "Gestion du butin de raid"
local L = addon.L
L.need, L.greed, L.pass = "Besoin", "Cupidité", "Passer"
L.start, L.stop = "Démarrer la session", "Terminer la session"
L.calculate, L.retry = "Calculer le lot", "Relancer"
L.empty, L.pending = "Aucun loot", "Échange à vérifier :"
L.rolling, L.waiting = "Roll en cours", "En attente d’attribution"
L.pending_delivery, L.no_winner = "À remettre", "Sans gagnant"
L.finishFirst = "KomparaLoot : termine les rolls et calcule les attributions avant de clore la session."
