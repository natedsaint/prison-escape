class_name Choice
extends Resource
## A clickable option. Its outcomes are checked in order and the first one whose
## condition passes is used, so the same choice can behave differently
## depending on earlier choices. Put the unconditional outcome last.

@export var label := ""
@export var icon: Texture2D
## The choice is hidden unless this passes. Empty means always shown.
@export var condition := ""
@export var outcomes: Array[Outcome] = []

# Pure data on purpose: resolving outcomes lives in GameState.pick_outcome(), so
# this script never references autoloads and stays loadable in editor tools.
