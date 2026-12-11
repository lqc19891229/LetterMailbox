extends RefCounted

# UTC-based fictional world clock, independent of OS time zone.
const DAY_SECONDS := 86400
const LOG_LIMIT := 12
var schedules: Dictionary = {}

func _init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/npc_schedules.json"))
	if parsed is Dictionary:
		schedules = parsed

func snapshot(npc: String, timestamp: int) -> Dictionary:
	var hour := int(posmod(timestamp, DAY_SECONDS) / 3600.0)
	var slots: Array = schedules.get(npc, [])
	var selected: Dictionary = {"hour":0, "activity":"日常", "energy":60, "availability":1.0, "events":["今天一切如常。"]}
	for slot in slots:
		if int(slot.hour) <= hour:
			selected = slot
		else:
			break
	var day := int(floor(timestamp / float(DAY_SECONDS)))
	var events: Array = selected.get("events", [])
	var event := "今天一切如常。"
	if not events.is_empty():
		event = str(events[posmod(day + int(selected.hour), events.size())])
	return {"activity":selected.activity, "energy":int(selected.energy), "availability":float(selected.availability), "event":event, "slot_id":"%d:%d" % [day, int(selected.hour)], "time":timestamp}

# Record only observed activity slots, never replay unbounded offline ticks.
func observe(npc: String, memory: Dictionary, timestamp: int) -> Dictionary:
	var current := snapshot(npc, timestamp)
	var life: Dictionary = memory.get("life", {})
	var log_entries: Array = life.get("log", [])
	if life.has("last_at") and timestamp < int(life.last_at):
		return current
	if str(life.get("last_slot", "")) != str(current.slot_id):
		log_entries.append(current.duplicate(true))
		while log_entries.size() > LOG_LIMIT:
			log_entries.pop_front()
	life["last_slot"] = current.slot_id
	life["last_at"] = timestamp
	life["log"] = log_entries
	memory["life"] = life
	return current

func select_sender(brain, names: Array, memories: Dictionary, timestamp: int, roll: float) -> String:
	if names.is_empty():
		return ""
	var weights: Array[float] = []
	var total := 0.0
	for npc in names:
		var current := snapshot(str(npc), timestamp)
		var weight := maxf(0.1, brain.utility(str(npc), memories.get(npc, {}), timestamp) * float(current.availability))
		weights.append(weight)
		total += weight
	var remaining := clampf(roll, 0.0, 0.999999) * total
	for i in range(names.size()):
		remaining -= weights[i]
		if remaining < 0.0:
			return str(names[i])
	return str(names.back())
