extends Node2D

signal move_selected(move_index: int)

var pause = false

@export var grammarite_node : Node = null # player grammarite

@onready var item_screen = preload("res://Scenes/ItemScreen.tscn")
@onready var question_screen = preload("res://Scenes/QuestionScreen.tscn")
var questions: Node2D = null

enum InputState { ACTION_BUTTONS, MOVE_LIST, WAITING, QUESTIONING, EATING, QUESTION_RESULT }
var input_state = InputState.ACTION_BUTTONS


var ans = -1
var active_question: Dictionary = {}

# for the action buttons
enum Buttons { FIGHT, SWITCH, ITEM, RUN }
var selected_button: int = Buttons.FIGHT
@onready var buttons: Dictionary = {
	Buttons.FIGHT: $Buttons/fight,
	Buttons.SWITCH: $Buttons/switchPkmn,
	Buttons.ITEM: $Buttons/item,
	Buttons.RUN: $Buttons/run,
}

# for moves
const SELECT_ARROW_Y = 6
const DISTANCE_BETWEEN_MOVES = 12
const NUM_MOVES = 4

const QUESTION_ARROW_POS = [
	Vector2(-22,0),
	Vector2(95,0),
	Vector2(-22,35),
	Vector2(95,35),
]

@onready var info_text = $InfoText

func _ready():
	set_active_option()
	show_correct_menu()
	update_arrow_pos()


func set_info_text(content):
	info_text.text = content
	info_text.visible = true
func hide_info_text():
	info_text.text = ""
	info_text.visible = false

func show_correct_menu():
	selected_button = 0
	if input_state == InputState.ACTION_BUTTONS:
		$Buttons.visible = true
		$MoveList.visible = false
		set_active_option()
		hide_info_text()
	elif input_state == InputState.MOVE_LIST:
		$Buttons.visible = false
		$MoveList.visible = true
		grammarite_node.update_moves()
		update_arrow_pos()
		hide_info_text()
	elif input_state == InputState.WAITING or input_state == InputState.QUESTION_RESULT:
		$Buttons.visible = false
		$MoveList.visible = false

# for moves
func update_arrow_pos():
	$MoveList/Arrow.position.y = SELECT_ARROW_Y + (selected_button % NUM_MOVES) * DISTANCE_BETWEEN_MOVES
# for questions
func update_selected_option():
	if questions.uses_answer_list():
		questions.highlight_answer(selected_button)
		return
	questions.get_node("TextureRect").position = QUESTION_ARROW_POS[selected_button]
# for actions
func set_active_option():
	for i in range(len(buttons)):
		buttons[i].frame = 0
	buttons[selected_button].frame = 1


func ask_question():
	questions = question_screen.instantiate()
	var question = Utils.get_question_by_grade(5)
	active_question = question.duplicate(true)
	ans = question["Answer"]

	var vite = questions.get_node("Vitamins")
	vite.visible = true
	if Utils.remove_from_inventory(question["Type"]+" Vitamin"):
		Utils.add_to_inventory(question["Type"]+" Vitamin")
		vite.get_node("Sprite2D").texture = load("res://Assets/Items/"+question["Type"]+" Vitamin.png")
	elif Utils.remove_from_inventory("Ultimate Vitamin"):
		Utils.add_to_inventory("Ultimate Vitamin")
		vite.get_node("Sprite2D").texture = load("res://Assets/Items/Ultimate Vitamin.png")
	else:
		vite.visible = false
	Utils.get_scene_manager().add_child(questions)
	questions.set_question_text(question["Question"], question["Options"])

	input_state = InputState.QUESTIONING
	selected_button = 0
	update_selected_option()
	
	
	while input_state == InputState.QUESTIONING or input_state == InputState.EATING or input_state == InputState.QUESTION_RESULT:
		if input_state == InputState.EATING:
			if Utils.remove_from_inventory(question["Type"]+" Vitamin") or Utils.remove_from_inventory("Ultimate Vitamin"):
				selected_button = question["Answer"]
				input_state = InputState.QUESTION_RESULT
				await handle_question_result(true, question)
			else:
				input_state = InputState.QUESTIONING
		else:
			await get_tree().process_frame
	
	questions.queue_free()
	questions = null
	ans = -1
	
	return selected_button == question["Answer"]

func handle_question_result(is_correct: bool, question: Dictionary):
	pause = true
	questions.show_result(is_correct, question, selected_button)
	await questions.result_continued
	input_state = InputState.WAITING
	pause = false

func stop():
	pause = true
	await get_tree().create_timer(0.1).timeout
	pause = false
	

func _input(event):
	if pause: return
	match input_state:
		InputState.ACTION_BUTTONS:
			if event.is_action_pressed("ui_down"):
				if selected_button < 2: selected_button += 2
				set_active_option()
			elif event.is_action_pressed("ui_up"):
				if selected_button > 1: selected_button -= 2
				set_active_option()
			elif event.is_action_pressed("ui_left"):
				if selected_button % 2 != 0: selected_button -= 1
				set_active_option()
			elif event.is_action_pressed("ui_right"):
				if selected_button % 2 == 0: selected_button += 1
				set_active_option()
			elif event.is_action_pressed("z"):
				match selected_button:
					Buttons.RUN:
						if "random" in get_parent().get_node("BattleManager").trainer:
							Utils.get_scene_manager().transition_exit_battle()	
					Buttons.FIGHT:
						input_state = InputState.MOVE_LIST
						show_correct_menu()
					Buttons.SWITCH:
						input_state = InputState.WAITING
						show_correct_menu()
						var party = Utils.get_party()
						
						var index = await Utils.get_scene_manager().transition_to_select_screen()
						
						if party[index]["Health"] > 0:
							var temp = party[0]
							party[0] = party[index]
							party[index] = temp
							
							Utils.set_party(party)
						
						get_parent().get_node("Grammarite").setup()
						
						input_state = InputState.ACTION_BUTTONS
						show_correct_menu()
					Buttons.ITEM:
						input_state = InputState.WAITING
						show_correct_menu()
						var items = item_screen.instantiate()
						items.in_battle = true
						get_parent().add_child(items)
		InputState.MOVE_LIST:
			if event.is_action_pressed("x"):
				input_state = InputState.ACTION_BUTTONS
				show_correct_menu()
			elif event.is_action_pressed("ui_down"):
				selected_button = (selected_button + 1) % NUM_MOVES
				update_arrow_pos()
			elif event.is_action_pressed("ui_up"):
				selected_button = (selected_button + NUM_MOVES - 1) % NUM_MOVES
				update_arrow_pos()
			elif event.is_action_pressed("z"):
				var move = selected_button
				var correct = await ask_question()
				
				if correct:
					var party = Utils.get_party()
					if party[0]["PP"][move] > 0: 
						party[0]["PP"][move] -= 1
						Utils.set_party(party)
						# emit signal
						move_selected.emit(move) 
					else:
						# emit struggle
						move_selected.emit(-1) 
				else:
					# emit failure
					move_selected.emit(-2) 
				
				show_correct_menu()
		InputState.QUESTIONING:
			if questions.uses_answer_list() and (event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up")):
				var step = 1 if event.is_action_pressed("ui_down") else 3
				selected_button = (selected_button + step) % 4
				update_selected_option()
				return
			if event.is_action_pressed("ui_down"):
				if selected_button < 2:
					selected_button += 2
					update_selected_option()
			elif event.is_action_pressed("ui_up"):
				if selected_button > 1:
					selected_button -= 2
					update_selected_option()
			elif event.is_action_pressed("ui_right"):
				if selected_button%2 == 0:
					selected_button += 1
					update_selected_option()
			elif event.is_action_pressed("ui_left"):
				if selected_button%2 != 0:
					selected_button -= 1
					update_selected_option()
			elif event.is_action_pressed("z"):
				var is_correct = (selected_button == ans)
				input_state = InputState.QUESTION_RESULT
				stop()
				handle_question_result(is_correct, active_question)
			elif event.is_action_pressed("q"):
				input_state = InputState.EATING
		InputState.QUESTION_RESULT:
			pass # The result screen owns its Continue input.
