class_name Session
## Whether friends are in the game. Alone, menus pause the game; together they must not, or one
## would stand still for everybody, so the hero and his car just stop listening meanwhile.

static var online := false
## A menu is open during a game with friends.
static var reading := false


## Call when a menu opens (true) or closes.
static func hold(tree: SceneTree, on: bool) -> void:
	reading = on and online
	tree.paused = on and not online


## For menus that do not stop the game even when he plays alone: the hero only stops listening.
static func read(on: bool) -> void:
	reading = on


static func is_held(tree: SceneTree) -> bool:
	return tree.paused or reading


## Keeps an open menu open.
static func set_online(tree: SceneTree, on: bool) -> void:
	var held := is_held(tree)
	online = on
	hold(tree, held)
