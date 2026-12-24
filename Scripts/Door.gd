extends Area2D

@export var next_scene_path = "" # (String, FILE)
@export var is_invisible: bool = false
@export var texture : Texture2D = null

@export var spawn_location: Vector2 = Vector2(0, 0)
@export var spawn_direction: Vector2 = Vector2(0, 0)

@onready var sprite = $Sprite2D
@onready var anim_player = $AnimationPlayer

var player_entered = false

func _ready():
	if texture != null:
		sprite.texture = texture
	
	if is_invisible:
		sprite.texture = null
	sprite.visible = false
	var player = Utils.get_player()
	
	player.connect("player_entering_door_signal", Callable(self, "enter_door"))
	player.connect("player_entered_door_signal", Callable(self, "close_door"))

func enter_door():
	# The movement ray can reach a door before the body overlaps its area.
	# Select the actual doorway hit, rather than waiting for body_entered.
	var player = Utils.get_player()
	var target = player.door_ray.get_collider()
	if target == null:
		target = player.inside_door_ray.get_collider()
	if target == self:
		player_entered = true
	if player_entered:
		anim_player.play("OpenDoor")
	
func close_door():
	if player_entered:
		anim_player.play("CloseDoor")

func door_closed():
	if player_entered:
		if next_scene_path == "res://Scenes/GrammariteCenterInside.tscn":
			var last_center = str(get_parent().name)[-1] # gets the number of this center
			Utils.set_last_center(int(last_center))
			Utils.get_scene_manager().transition_to_grammarite_center()
		elif next_scene_path == "res://Scenes/mom_pop_inside.tscn":
			Utils.set_shop_exit(global_position + Vector2(0, 16)) # saves tile below door for exit
			Utils.get_scene_manager().transition_to_scene(next_scene_path, spawn_location, spawn_direction)
		elif next_scene_path == "Shop Exit":
			var way_out = Utils.get_shop_exit()
			Utils.get_scene_manager().transition_to_scene(way_out["Scene"], Vector2(way_out["x"], way_out["y"]), Vector2.DOWN)	
		else:
			Utils.get_scene_manager().transition_to_scene(next_scene_path, spawn_location, spawn_direction)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("Player"):
		player_entered = true


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("Player"):
		player_entered = false

# Older inherited doors in Town still use these signal names.
func _on_Door_body_entered(body: Node2D) -> void:
	_on_body_entered(body)

func _on_Door_body_exited(body: Node2D) -> void:
	_on_body_exited(body)
