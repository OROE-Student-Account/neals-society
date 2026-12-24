extends "res://Scripts/SceneManager.gd"
## F6 this preview to start in Lluvia; the normal game's starting position is unchanged.
func _ready() -> void:
 var player=Utils.get_player()
 player.set_spawn(Vector2(5168,-1072),Vector2.UP)
