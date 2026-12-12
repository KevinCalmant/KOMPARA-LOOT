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
L.proposed, L.delivered, L.cancelled = "À confirmer", "Remis", "Annulé"
L.cloth, L.leather, L.mail, L.plate = "Tissu", "Cuir", "Mailles", "Plaques"
L.trinket, L.weapon, L.other = "Bijoux", "Armes", "Autres"
L.confirm, L.trade, L.done, L.cancel = "Attribuer", "Échanger avec ", "Marquer remis", "Annuler le don"
L.log, L.admin, L.loot = "Historique", "Délégation", "Butin"
L.leader, L.assign = "Chef de raid", "Appliquer"
L.manager = "Responsable actuel"
L.verify = "Vérifie la remise au gagnant, puis clique à nouveau."
L.sure = "Clique à nouveau pour annuler définitivement."
L.unavailable = "Action impossible. Vérifie le sac, la cible et la distance."
L.finishFirst = "Termine les jets, les attributions et les remises avant de clore la session."
L.check = "Vérifier"
L.allow = "Éligibilité vérifiée"
L.warning = "Vérifie que cet objet peut être échangé avec tous les participants de la guilde."
L.results = "Résultats"
