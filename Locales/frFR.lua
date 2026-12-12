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
L.location, L.missing = "Sac %d, case %d", "Copie introuvable"
L.manualTrade = "Placement manuel après vérification du délai et du destinataire."
L.loading = "Objet en cours de chargement"
L.placeManually = "Vérifie %s (%s), le délai et l’éligibilité de %s avant de placer la copie toi-même."
L.warning = "Vérifie la provenance du raid, le délai d’échange et l’éligibilité de tous les membres de la guilde présents avant de valider."
L.reviewFirst = "Ouvre Vérifier pour valider ou écarter chaque copie en attente."
L.dismiss, L.ignoreAgain = "Écarter", "Clique à nouveau pour écarter cette copie de la liste."
L.absent = "Absent. Sélectionne le chef puis applique pour reprendre."
L.sync = "Resynchroniser"
L.results = "Résultats"
L.sim = {
    title = "SIMULATION    •    20 joueurs    •    6 objets",
    items = { "Anneau d’aurore", "Anneau d’aurore", "Heaume", "Robe", "Bijou", "Cape" },
    start = "Les joueurs ont voté. Choisis ton jet pour la cape ou laisse le temps expirer.",
    closed = "Temps écoulé. Tous ont passé sur le bijou. Les anneaux sont deux copies distinctes.",
    tie = "Léa gagne le heaume sans concurrence. Max reçoit le premier anneau. Égalité sur la robe à 88.",
    rerolled = "Nora et Milo rejouent seuls. Nora gagne avec 92. Le bijou reste sans gagnant.",
    retry = "Le bijou est relancé. Iris fait 67 en Cupidité.",
    assigned = "Le deuxième lot est attribué. Les responsables doivent encore valider la robe et le heaume.",
    confirmed = "%s confirme l’attribution de l’objet nº %d.",
    interrupted = "Échange interrompu pour l’anneau nº 1. Il reste à remettre. Aucune entrée dans l’historique.",
    cancelled = "Distribution du bijou annulée. Les autres objets restent à remettre.",
    delivered = "Objet nº %d remis à %s. Une seule entrée pour cette copie.",
    step = "Étape suivante", auto = "Lecture auto", pause = "Pause", reset = "Recommencer",
    log = "Remises fictives", exit = "Quitter", you = "Toi", tieLabel = "Départage",
}
L.sim.takeover, L.sim.interrupt = "Reprendre", "Interrompre"
L.sim.waiting = "Échange interrompu pour l’objet nº %d. Tu peux réessayer ou annuler la distribution."
L.sim.skip = "Distribution annulée pour l’objet nº %d. Aucune remise enregistrée pour cette copie."
L.sim.complete = "Simulation terminée. Seules les remises confirmées figurent ci-dessous. Aucune donnée sauvegardée."
