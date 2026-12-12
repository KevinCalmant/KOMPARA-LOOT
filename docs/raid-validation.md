# Vérifier la distribution en raid

Décompresser KomparaLoot dans Interface/AddOns sur les clients participants. Vérifier que le fichier KomparaLoot.toc se trouve directement dans le dossier KomparaLoot. Ouvrir le panneau avec `/komparaloot`.

## Parcours à tester sur le client cible

1. Former un raid avec le chef et deux membres de sa guilde. Démarrer la session avant le butin. Dans Délégation, parcourir les catégories avec les flèches. Faire défiler les membres avec le bouton central, puis appliquer. Désigner deux responsables différents pour les plaques et le tissu.
2. Recevoir deux exemplaires identiques sur le chef lors d’une rencontre. Les pièces d’équipement librement échangeables doivent déclencher deux jets indépendants de 30 secondes. Pour les objets liés, utiliser Vérifier seulement après avoir contrôlé que tous les participants de la guilde peuvent recevoir la pièce. Si seuls certains joueurs sont éligibles, gérer cet objet hors addon.
3. Laisser passer tout le monde sur un objet et relancer ce jet. Tester ensuite un seul demandeur sur les plaques et deux sur le tissu. Un responsable peut calculer le lot quand les jets sont clos. Confirmer le tissu en premier. À priorité égale, le seul demandeur des plaques doit déjà avoir été compté.
4. Retirer un responsable avant sa confirmation. Vérifier que sa ligne disparaît et que le chef peut confirmer. Pour les catégories sans responsable, le calcul attribue directement les pièces.
5. Déplacer la copie gagnée dans un autre sac. Hors combat, essayer Échanger avec le gagnant hors de portée, puis à proximité. Contrôler le destinataire et la pièce avant acceptation. Si le client interdit le placement automatique ou ne fournit pas l'identité du destinataire, effectuer l’échange manuellement. Les deux joueurs acceptent dans WoW.
6. Interrompre un échange et vérifier que la remise reste en attente. Réessayer. Après vérification de la réception, cliquer deux fois sur Marquer remis en moins de huit secondes. Pour un gain du chef, la pièce reste dans ses sacs. Annuler une autre attribution et vérifier son absence de l’historique.
7. Terminer la session, effectuer un `/reload` et vérifier la présence d’une seule ligne par exemplaire remis dans Historique. Les données sont locales au compte WoW du chef.

Les tests Lua simulent les API du jeu. Relever la version du client, les éventuels blocages d’actions protégées et les événements de réception observés en raid. La détection automatique associe ENCOUNTER_LOOT_RECEIVED à l’arrivée dans les sacs dans un délai de 30 secondes. Une réception uniquement par échange entre joueurs ne fournit pas forcément cet événement.
