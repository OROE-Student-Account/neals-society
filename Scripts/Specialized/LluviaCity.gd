extends Node2D
## Editable city dressing and story controller. No changes to the canal tilemap.
const P = preload("res://Scripts/Specialized/LluviaProgress.gd")
const WRAP = preload("res://Scripts/Specialized/GrawaiiEvidence.gd")
const DIALOGUE = preload("res://Scripts/DialogueNode.gd")
const SEA_BLOCK = preload("res://Scenes/Specialized/SeaRouteBlock.tscn")
## Narrowest part of the canal mouth east of the long bridge (world position).
const SEA_BLOCK_POSITION := Vector2(6424,-1424)
const RALLY_TRAINER := "Lluvia Rally Grunts"
const SPELLING_QUESTIONS := [
	{"Question": "The rain is persistent: it has continued all day. What does 'persistent' mean?", "Options": ["Continuing", "Very brief"], "Answer": 0, "Explanation": "Persistent means continuing for a long time. 'All day' is the context clue."},
	{"Question": "Which spelling completes: 'This umbrella is ___ for keeping my books dry'?", "Options": ["neccessary", "necessary"], "Answer": 1, "Explanation": "Necessary has one c and two s letters: n-e-c-e-s-s-a-r-y."},
	{"Question": "The narrow lane was congested with shoppers. What does 'congested' mean?", "Options": ["Crowded", "Deserted"], "Answer": 0, "Explanation": "Congested means crowded or blocked. The shoppers in a narrow lane help you work out its meaning."}
]
var busy := false
var interaction_after := 0
var selected_choice := -1
var pending_battle := false
var victory_pending := false
var craft_pending := false
var refresh_timer := 0.0
var interactions: Array[Node] = []
var escorting := false
var sea_block: StaticBody2D

func _ready() -> void:
	sea_block = SEA_BLOCK.instantiate()
	sea_block.position = to_local(SEA_BLOCK_POSITION)
	add_child(sea_block)
	interactions.assign(find_children("Interaction", "Marker2D", true, false))
	call_deferred("_connect_manager")

func _connect_manager() -> void:
	Utils.get_scene_manager().get_node("CurrentScene").child_entered_tree.connect(_on_scene_child)
	Utils.get_scene_manager().menu.child_entered_tree.connect(_on_menu_child)
	if P.rally_won() and not P.read(P.RALLY).get("AftermathSeen",false): victory_pending=true
	call_deferred("refresh_world")

func _available() -> bool:
	if busy or not is_visible_in_tree() or Time.get_ticks_msec() < interaction_after: return false
	var manager = Utils.get_scene_manager()
	var player = Utils.get_player()
	return player != null and player.is_physics_processing() and not player.is_moving and manager.menu.screen_loaded == manager.menu.ScreenLoaded.NOTHING and not manager.get_node("ScreenTransition/AnimationPlayer").is_playing()

func _process(delta: float) -> void:
	refresh_timer -= delta
	if refresh_timer <= 0:
		refresh_timer = 1.0
		refresh_world()
	if victory_pending and _available():
		victory_pending = false
		talk_to("rally_aftermath")
	elif craft_pending and _available():
		craft_pending = false
		talk_to("craft_success")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not _available(): return
	var player = Utils.get_player()
	var local := to_local(player.global_position)
	# Only intercept J inside this city and its nearby jungle search area.
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_J and Rect2(-272,-1408,2512,2096).has_point(local):
		get_viewport().set_input_as_handled()
		_open_menu("Quest")
		return
	if not event.is_action_pressed("z"): return
	var facing: Vector2 = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN][player.facing_direction]
	var chosen: Node = null
	var nearest := 100.0
	for target in interactions:
		if not is_instance_valid(target) or not target.is_visible_in_tree(): continue
		var offset: Vector2 = target.global_position - (player.global_position + Vector2(8,8))
		if offset.dot(facing) >= 3 and offset.dot(facing) <= 32 and absf(offset.cross(facing)) <= 15 and offset.length() < nearest:
			chosen = target; nearest = offset.length()
	if chosen != null:
		get_viewport().set_input_as_handled()
		talk_to(str(chosen.get_meta("actor_id")))

func refresh_world() -> void:
	var won := P.rally_won()
	var departed: bool = won and P.read(P.RALLY).get("AftermathSeen",false)
	for actor in ["RallySpeaker", "RallyGrunt", "RallyFlagLeft", "RallyFlagRight", "RallyBanner"]:
		var n = get_node_or_null(actor)
		if n == null: continue
		n.visible = not departed
		if n.has_node("Body"): n.get_node("Body").collision_layer = 0 if departed else 2
	var grandfather = get_node_or_null("Grandfather")
	if grandfather and not escorting:
		grandfather.position = to_local(Vector2(5216,-1008)) if P.rescued() else to_local(Vector2(6512,-2160))
	var city = get_parent()
	for pair in [["ConcreteJungleBlock",won],["TheHeightsBlock",P.rescued()]]:
		var blocker = city.get_node_or_null(pair[0])
		if blocker:
			blocker.visible = not pair[1]
			blocker.collision_layer = 0 if pair[1] else 2

	# Stay open for a player already past it, so older saves can walk back.
	var player = Utils.get_player()
	var past_block: bool = player != null and player.global_position.x >= SEA_BLOCK_POSITION.x - 8
	var sea_open: bool = P.sea_route_open() or past_block
	sea_block.visible = not sea_open
	sea_block.collision_layer = 0 if sea_open else 2

func talk_to(actor: String) -> void:
	if busy: return
	busy = true
	var release := true
	if actor in ["shop", "crafter", "medic"]: await _deliver(actor)
	match actor:
		"welcome":
			await _say("Welcome to Lluvia: wet streets, bright windows, and more words than umbrellas. The fountain square is across the little western bridge.", "City Guide")
			await _say("Team rammarG has gathered at the water tower, north of the square. Look for the purple flags. Press J in the city to review your quests.", "City Guide")
			if P.read(P.RALLY).get("Progress", "Incoming") == "Incoming": P.write(P.RALLY,{"Progress":"Started","CurrentObjective":"Visit the water tower north of the fountain square. Speak to the rammarG speaker."})
		"rally", "rally_notice": await _rally()
		"rally_aftermath":
			await _say("A: Fine! We are going back to base! B: But my speech! I spent all tomorrow writing it!", "Team rammarG")
			await _say("They left toward the Concrete Jungle. The route crew has cleared the northern passage. Ask around the square about Kom Ma-King's grandfather.", "City Resident")
			P.write(P.RALLY,{"AftermathSeen":true})
			refresh_world()
		"square_witness", "shop_witness", "trail_witness": await _clue(actor)
		"grandfather": await _grandfather()
		"bus", "driver": release = await _bus()
		"workshop":
			await _say("SHARD LAB: Talk to the crafter on the left for a free sample lesson. The harvester on the right can explain how harvesting works.", "<none>")
		"crafter": release = await _crafter()
		"harvester":
			await _say("Harvesting exchanges one of your Grammarites for a shard of one of its types. The selected Grammarite leaves your party. You must keep at least one Grammarite.", "Harvester")
			await _say("You don't need to harvest a partner for our introductory lesson. The crafter provides sample shards for that.", "Harvester")
			if await _ask("Open the harvester? Read the selected partner carefully before confirming.",["Open harvester","Not now"],"Harvester") == 0:
				_open_menu("Harvester"); release = false
		"craft_success": await _say("You made a Comma! Grammar and Supply shards work together in this recipe. Your first creation is recorded in the quest journal.","Crafter")
		"shop":
			await _say("Welcome to the Mom & Pop Shop! Books, supplies, and things to keep your adventure going.", "Shopkeeper")
			if await _ask("Would you like to browse?",["Browse","Later"],"Shopkeeper") == 0:
				_open_menu("Shop"); release = false
		"spelling", "spelling_partner": await _spelling()
		"courier": await _courier()
		"medic":
			if await _ask("Rainy days are easier with a healthy party. Would you like free care?",["Heal party","Later"],"Rain Medic") == 0:
				_heal_party()
				await _say("Your Grammarites are rested and their moves are ready. Come back whenever you need help.","Rain Medic")
		"journal": _open_menu("Quest"); release = false
		"jungle":
			await _say("CONCRETE JUNGLE: Follow the northern green passage. The grandfather was last seen near a mossy bench along the southern trail. Stay on the path if you want to avoid wild encounters.","<none>")
			if not P.rally_won(): await _say("The route crew is holding the passage during the rally. Resolve the gathering at the water tower first.","Route Crew")
		"sea_route": await _say("The water route is closed while the streets are flooding. Kom Ma-King's grandfather is still missing, too. We'll reopen it once he's home safe.","Route Crew")
		"fan": await _say("The Lluvia Bisons are going all the way this year! I brought an umbrella for the game. Then I remembered it was indoors.","Bisons Fan")
		"shop_sign": await _say("MOM & POP SHOP: Books, supplies, and snacks. Speak to the shopkeeper to browse.","<none>")
		"entry_sign": await _say("WELCOME TO LLUVIA CITY. Expect rain. Bring an umbrella.","<none>")
		"bus_sign": await _say("HEIGHTS BUS: Show your bus pass to the driver to ride.","<none>")
		"tower_sign": await _say("LLUVIA WATER TOWER: Clean water for the whole city.","<none>")
		"spelling_sign": await _say("TEAM SPELLING: Think you can spell? Talk to the host to find out!","<none>")
		"spectator": await _say("They say grammar slows everyone down. But yesterday a missing word sent my delivery to the wrong shop. Maybe clear directions would help?", "City Resident")
		_:
			await _say("I came for the shops. I stayed because I forgot which direction the bus stop was. Northwest. I've written it down now.","Lluvia Resident")
	_finish(release)

func _rally() -> void:
	if P.rally_won():
		await _say("The rally has ended. The tower supplies water, not speeches, again. The northern route to the Concrete Jungle is open.","Route Crew")
		return
	if not P.read(P.RALLY).get("SpeechSeen",false):
		P.write(P.RALLY,{"Progress":"Started","SpeechSeen":true,"CurrentObjective":"Challenge the rammarG speaker at the water tower. Heal at the fountain square if needed."})
		await _say("Rules confine us! Workers spend too long choosing words! Pipelines needed redirecting, but everyone was talking, talking, talking!", "rammarG Speaker")
		await _say("So we removed the instructions. Now nobody knows where the water should go. Wait... that wasn't in the speech.","rammarG Grunt")
		await _say("Clear words help people understand one another. Let's settle this with our Grammarites!", "rammarG Speaker")
	if await _ask("Challenge the rally grunts?",["Battle","Prepare first"],"rammarG Speaker") != 0: return
	if not _can_battle():
		await _say("Bring a healthy Grammarite first. The Rain Medic waits west of the fountain.","<none>"); return
	var state: Dictionary = Utils.load_json_file("res://Data/Scenes.json")
	if not state.has("Town"): state["Town"] = {}
	if not state["Town"].has("Trainers"): state["Town"]["Trainers"] = {}
	state["Town"]["Trainers"][RALLY_TRAINER] = {"Talked":false}
	Utils.save_json_file("res://Data/Scenes.json",state)
	pending_battle = true
	Utils.get_scene_manager().transition_to_battle(RALLY_TRAINER)

func _on_scene_child(child: Node) -> void:
	if not pending_battle or not child.has_node("BattleManager"): return
	var bm = child.get_node("BattleManager")
	if bm.trainer == RALLY_TRAINER: bm.battle_ended.connect(_on_battle_ended, CONNECT_ONE_SHOT)
func _on_battle_ended(won: bool) -> void:
	pending_battle = false
	if not won: return
	P.write(P.RALLY,{"Won":true})
	P.complete(P.RALLY,"Rally cleared. The northern Concrete Jungle passage is open. Ask the fountain witness about the grandfather.")
	victory_pending = true
	refresh_world()

func _clue(actor: String) -> void:
	if P.rescued():
		await _say("The grandfather is safe by the fountain now. Your bus pass is ready; the bus stop is in the northwest.","City Resident"); return
	if P.read(P.GRANDPA).get("Progress","Incoming") == "Incoming":
		P.write(P.GRANDPA,{"Progress":"Started","CurrentObjective":"Ask the resident beside the central fountain about Kom Ma-King's grandfather."})
	var state := P.read(P.GRANDPA)
	match actor:
		"square_witness":
			P.write(P.GRANDPA,{"SquareClue":true,"CurrentObjective":"The grandfather left the square for the shops. Ask the umbrella shopper east of Mom & Pop."})
			await _say("Kom Ma-King's grandfather? He usually sits here, but this morning he went to the shops. Ask the shopper with an umbrella beside Mom & Pop.","Fountain Resident")
		"shop_witness":
			P.write(P.GRANDPA,{"ShopClue":true,"CurrentObjective":"The shopper saw him head northeast. Ask the witness beside the Concrete Jungle entrance."})
			await _say("He asked for a bus pass, then wandered northeast instead of northwest. The route witness near the green passage may have seen him.","Shopper")
		"trail_witness":
			P.write(P.GRANDPA,{"TrailClue":true,"CurrentObjective":"Find the grandfather beside a mossy bench on the southern Concrete Jungle trail, beyond the northern passage."})
			await _say("I saw him enter the Concrete Jungle. He was following the path toward the mossy benches on the southern trail. Please check on him.","Trail Witness")
			if not P.rally_won(): await _say("The crew will open this passage once the rammarG gathering at the water tower is settled.","Trail Witness")
	# Preserve the most advanced recorded objective when speaking to earlier witnesses again.
	state = P.read(P.GRANDPA)
	if state.get("TrailClue",false): P.write(P.GRANDPA,{"CurrentObjective":"Search the southern Concrete Jungle trail for the grandfather. Resolve the water-tower rally if the northern passage is blocked."})
	elif state.get("ShopClue",false): P.write(P.GRANDPA,{"CurrentObjective":"Ask the witness beside the Concrete Jungle entrance northeast of the square."})

func _grandfather() -> void:
	if P.rescued():
		await _say("Thank you again. That bus pass will take you toward The Heights. The stop is northwest of this square. Persobole is the disciple you should meet next.","Grandaddy Grammar"); return
	if not P.rally_won():
		await _say("You found me! I need a clear route home. Please settle the trouble at the city water tower first.","Grandaddy Grammar");return
	await _say("Who are you? Where am I? Oh, I wandered off again. You passed my grandson's grammar school? Then I can trust you to help me home.","Grandaddy Grammar")
	if await _ask("Escort him back to the fountain square?",["Let's go","I'll return"],"Grandaddy Grammar") != 0:return
	escorting=true
	P.write(P.GRANDPA,{"Progress":"Started","Rescued":true,"BusPass":true})
	P.complete(P.GRANDPA,"Grandfather rescued. Bus pass issued! Return to the northwest bus stop for the Heights route.")
	Utils.update_obstacle("TheHeightsBlock",true,"Town")
	refresh_world()
	await _say("Take my bus pass. It is valid for the Heights route. The driver waits at the northwest stop. Thank you for bringing me back safely.","Grandaddy Grammar")
	_travel(Vector2(5184,-992))

func _bus() -> bool:
	if not P.rescued():
		await _say("HEIGHTS ROUTE. A bus pass is required. Kom Ma-King's grandfather has one. Start by asking at the central fountain square.","Bus Driver")
		return true
	if await _ask("Your pass is valid. Travel to the eastern Heights approach?",["Board bus","Stay in Lluvia"],"Bus Driver") != 0:return true
	# The next town's map is unfinished; arrive at the existing road beyond the eastern bridge.
	await _play_bus_trip()
	_travel(Vector2(6464,-1440))
	return false
func _play_bus_trip() -> void:
	var player = Utils.get_player(); player.set_physics_process(false)
	var layer := CanvasLayer.new();layer.layer=50;add_child(layer)
	var backdrop := ColorRect.new();backdrop.color=Color(0.05,0.08,0.12,1);backdrop.size=Vector2(240,160);layer.add_child(backdrop)
	var sprite := Sprite2D.new();sprite.texture=load("res://Assets/Decoration/TheHeights/Bus going to the heights animation.png");sprite.hframes=10;sprite.centered=false;layer.add_child(sprite)
	for frame in 10:
		sprite.frame=frame
		await get_tree().create_timer(0.14).timeout
	layer.queue_free()
func _travel(destination: Vector2) -> void:
	var manager = Utils.get_scene_manager()
	var path: String = manager.get_node("CurrentScene").get_child(0).scene_file_path
	manager.transition_to_scene(path,destination,Vector2.DOWN)

func _crafter() -> bool:
	var state := P.read(P.CRAFT)
	if state.get("Progress","") == "Completed":
		await _say("Grammar + Supply makes a Comma. Check different combinations in the crafter. The sample lesson reward is already yours.","Crafter")
	elif not state.get("SamplesGiven",false):
		await _say("Welcome to the Shard Lab. I'll provide a Grammar Shard and a Supply Shard. Together they make a Comma. No partner needs to be harvested for this lesson.","Crafter")
		if await _ask("Try the sample crafting lesson?",["Try it","Later"],"Crafter") != 0:return true
		Utils.add_to_inventory("Grammar Shard");Utils.add_to_inventory("Supply Shard")
		P.write(P.CRAFT,{"Progress":"Started","SamplesGiven":true,"CurrentObjective":"Open the crafter. Select Grammar and Supply shards, then craft a Comma. Samples were supplied free."})
		await _say("Samples received. Choose Grammar and Supply in the crafting screen. If you stop, come back to resume; the samples remain in your inventory.","Crafter")
	else:
		await _replace_samples()
		await _say("Use Grammar and Supply shards to make a Comma. Your lesson will finish when you craft it. You can open your inventory or quest journal before continuing.","Crafter")
	if await _ask("Open the crafter now?",["Open crafter","Later"],"Crafter") == 0:
		_open_menu("Crafter");return false
	return true
## Hands back any lesson shard the player no longer has, so the quest can always be finished.
func _replace_samples() -> void:
	var replaced := false
	for shard in ["Grammar Shard","Supply Shard"]:
		if shard not in Utils.get_items():
			Utils.add_to_inventory(shard)
			replaced = true
	if replaced: await _say("Missing a sample shard? No problem. Here's a replacement.","Crafter")
func _on_menu_child(child: Node) -> void:
	if child.has_signal("crafted"): child.connect("crafted",_on_crafted)
func _on_crafted(result_name: String) -> void:
	if result_name != "Comma" or not P.read(P.CRAFT).get("SamplesGiven",false):return
	if P.complete(P.CRAFT,"Crafted a Comma from Grammar and Supply shards. Sample lesson complete."):
		craft_pending=true

func _spelling() -> void:
	var state := P.read(P.SPELLING)
	if state.get("Progress","") == "Completed":
		await _say("Three answers, three explanations. Good work! Team Spelling believes practice should help you learn, not punish a wrong guess.","Team Spelling");return
	if await _ask("Try a short spelling and vocabulary challenge? Progress saves after each correct answer.",["Try a question","Later"],"Team Spelling") != 0:return
	P.write(P.SPELLING,{"Progress":"Started"})
	var step: int = int(state.get("Step",0))
	var question: Dictionary = SPELLING_QUESTIONS[step]
	var answer := await _ask(question["Question"],question["Options"],"Team Spelling")
	if answer != question["Answer"]:
		await _say("Not quite. "+question["Explanation"]+" Come back and try this question again.","Team Spelling");return
	await _say("Correct! "+question["Explanation"],"Team Spelling")
	step+=1
	P.write(P.SPELLING,{"Step":step,"CurrentObjective":"Team Spelling: %d/3 questions completed. Speak to the market host for the next question."%step})
	if step==SPELLING_QUESTIONS.size():
		P.complete(P.SPELLING,"All three spelling and vocabulary challenges completed. Earned $30.",30)
		await _say("Challenge complete! Here's $30. Your explanations and progress are recorded.","Team Spelling")

func _courier() -> void:
	var state := P.read(P.DELIVERY)
	if state.get("Progress","") == "Completed":await _say("All three parcels delivered! Clear directions beat soggy guesses. Thank you.","Courier");return
	if state.get("Progress","") == "Started":
		await _say(state.get("CurrentObjective","Check the quest journal for your delivery stops."),"Courier");return
	await _say("Three parcels, one rainy afternoon. 'Retailer' means shopkeeper, 'artisan' means a skilled maker, and 'medic' means someone who provides medical care.","Courier")
	if await _ask("Deliver to the retailer, artisan, and medic?",["I'll help","Later"],"Courier") == 0:
		P.write(P.DELIVERY,{"Progress":"Started","Delivered":[],"CurrentObjective":"Deliver parcels to the retailer (Mom & Pop shopkeeper), artisan (crafter), and Rain Medic west of the fountain."})
		await _say("Speak to each recipient. The labels and remaining stops are in your quest journal.","Courier")
func _deliver(actor: String) -> void:
	var state := P.read(P.DELIVERY)
	if state.get("Progress","") != "Started":return
	var delivered: Array = state.get("Delivered",[])
	if actor in delivered:return
	delivered.append(actor)
	var names := {"shop":"retailer","crafter":"artisan","medic":"medic"}
	await _say("Parcel delivered to the %s. (%d/3)"%[names[actor],delivered.size()],"<none>")
	var remaining: Array[String]=[]
	for key in names:
		if key not in delivered:remaining.append(names[key])
	P.write(P.DELIVERY,{"Delivered":delivered,"CurrentObjective":"Deliver remaining parcels: "+", ".join(remaining)})
	if delivered.size()==3:
		P.complete(P.DELIVERY,"Three parcels delivered using the vocabulary clues. Earned $25.",25)
		await _say("Rain Check complete! The courier sent $25 for your help.","<none>")

func _heal_party() -> void:
	var party: Array = Utils.get_party()
	for member in party:
		if member.get("Name","").is_empty():continue
		member["Health"]=Utils.max_hp(member["Name"],member["Level"])
		var moves: Array=member.get("Moves",[])
		var pp: Array=[]
		for move in moves:pp.append(Utils.get_move(move).get("PP",0))
		member["PP"]=pp
	Utils.set_party(party)
func _can_battle() -> bool:
	for member in Utils.get_party():
		if not member.get("Name","").is_empty() and member.get("Health",0)>0:return true
	return false
func _open_menu(screen: String) -> void:
	var player=Utils.get_player();player.set_physics_process(false)
	player.anim_state.travel("Idle")
	Utils.get_scene_manager().transition_to_menu(screen)
func _choose(value: String) -> void:selected_choice=int(value)
func _ask(text: String, options: Array, speaker: String) -> int:
	selected_choice=-1
	var pages: Array[String] = WRAP.dialogue_pages(Utils,text)
	for i in pages.size()-1:await _say(pages[i],speaker)
	var line=DIALOGUE.new();line.text=pages.back();line.display=speaker
	for i in options.size():
		var option=DIALOGUE.new();option.option_name=options[i];option.is_end_node=true;option.function="_choose";option.func_node=self;option.args.assign([str(i)]);line.add_child(option)
	add_child(line)
	Utils.get_scene_manager().transition_to_dialogue(line)
	await Utils.get_scene_manager().get_node("DialogueBox").dialogue_ended
	await get_tree().process_frame
	line.queue_free()
	return selected_choice
func _say(text: String, speaker: String) -> void:
	for page in WRAP.dialogue_pages(Utils,text):
		var line=DIALOGUE.new();line.text=page;line.display=speaker;line.is_end_node=true;add_child(line)
		Utils.get_scene_manager().transition_to_dialogue(line)
		await Utils.get_scene_manager().get_node("DialogueBox").dialogue_ended
		line.queue_free()
func _finish(release: bool = true) -> void:
	busy=false;interaction_after=Time.get_ticks_msec()+250
	var player=Utils.get_player()
	if release and not pending_battle and Utils.get_scene_manager().menu.screen_loaded == Utils.get_scene_manager().menu.ScreenLoaded.NOTHING and not Utils.get_scene_manager().get_node("ScreenTransition/AnimationPlayer").is_playing():
		player.stop_input=false;player.set_physics_process(true)
