extends Node
## Bus de signaux global : le gameplay émet, l'interface écoute.
## Garder les systèmes découplés facilite l'ajout du multijoueur plus tard.

signal toast(text: String)
signal container_opened(container: Node, player: Node)
