extends Node
## Short tile-aligned ambient walk. Stops for the player, dialogue, menus and battles.
@export var steps := 2
var home := Vector2.ZERO
var destination := Vector2.ZERO
var direction := 1
var cooldown := 2.0
var walking := false
func _ready() -> void:
 home = get_parent().position
func _process(delta: float) -> void:
 var actor = get_parent()
 var manager = Utils.get_scene_manager()
 if not actor.is_visible_in_tree() or manager.menu.screen_loaded != manager.menu.ScreenLoaded.NOTHING: return
 var controllers = get_tree().get_nodes_in_group("lluvia_city")
 if not controllers.is_empty() and controllers[0].busy: return
 if walking:
  actor.position = actor.position.move_toward(destination, delta * 16.0)
  if actor.position.is_equal_approx(destination): walking = false; cooldown = 2.5
  return
 cooldown -= delta
 if cooldown > 0: return
 cooldown = 2.5
 if absf(actor.position.x - home.x) >= steps * 16: direction = -direction
 var offset := Vector2(direction * 16, 0)
 var query := PhysicsRayQueryParameters2D.create(actor.global_position + Vector2(0,-6), actor.global_position + Vector2(0,-6) + offset, 2)
 query.exclude = [actor.get_node("Body").get_rid()]
 if not actor.get_world_2d().direct_space_state.intersect_ray(query).is_empty(): direction = -direction; return
 # The player's body uses a separate layer; never walk through their tile.
 var player = Utils.get_player()
 if actor.global_position.distance_to(player.global_position + Vector2(8,8) - offset) < 20: return
 destination = actor.position + offset
 walking = true
