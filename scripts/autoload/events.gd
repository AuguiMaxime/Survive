extends Node
## Bus de signaux global : le gameplay émet, l'interface écoute.
## Garder les systèmes découplés facilite l'ajout du multijoueur plus tard.

signal toast(text: String)
signal container_opened(container: Node, player: Node)
## Un ennemi lâche du butin : la scène de jeu crée un sac au sol.
signal loot_dropped(pos: Vector2, items: Array)
## Bruit (tir...) : les zombies dans le rayon viennent voir.
signal noise(pos: Vector2, radius: float)
## Ouvrir la fenêtre de fabrication (ex. en touchant un établi).
signal crafting_requested
## Afficher un dialogue à choix : options = [[texte, Callable], ...].
signal dialog_requested(text: String, options: Array)
## Un passage s'ouvre ou se ferme (porte...) : les chemins sont à recalculer.
signal terrain_changed
## Un chunk contient un habitant de camp (marchand, survivant, pillard) : id, rôle, position.
signal npc_requested(id: String, role: String, pos: Vector2)
