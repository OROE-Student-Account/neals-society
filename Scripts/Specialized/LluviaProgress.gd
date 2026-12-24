extends RefCounted
## Lluvia progress uses the existing quest/save-slot files. Never reorder quest definitions.
const RALLY := "A Voice Above the Rain"
const GRANDPA := "Where's Grandaddy Grammar?"
const SPELLING := "Words Around Town"
const CRAFT := "Your First Creation"
const DELIVERY := "Rain Check"
static func quest_id(name: String) -> int:
 var definitions: Array = Utils.load_json_file("res://GrammariteData/Quests.json")
 for i in definitions.size():
  if definitions[i].get("Name", "") == name: return i
 return -1
static func read(name: String) -> Dictionary:
 var id := quest_id(name)
 var rows: Array = Utils.load_json_file("res://Data/Quests.json")
 if id < 0 or id >= rows.size(): return {"Progress": "Incoming"}
 return rows[id]
static func write(name: String, changes: Dictionary) -> void:
 var id := quest_id(name)
 if id < 0: return
 var rows: Array = Utils.load_json_file("res://Data/Quests.json")
 while rows.size() <= id: rows.append({"Progress": "Incoming"})
 rows[id].merge(changes, true)
 Utils.save_json_file("res://Data/Quests.json", rows)
static func complete(name: String, objective: String, money: int = 0) -> bool:
 var state := read(name)
 if state.get("Progress", "") == "Completed": return false
 write(name, {"Progress": "Completed", "CurrentObjective": objective, "RewardClaimed": true})
 if money > 0: Utils.set_money(Utils.get_money() + money)
 return true
static func rally_won() -> bool:
 return read(RALLY).get("Won", false)
## When the water route to Grawai'i opens. Change this to a surfboard check once Podunkville is built.
static func sea_route_open() -> bool:
 return rescued()
static func rescued() -> bool:
 return read(GRANDPA).get("Rescued", false)
