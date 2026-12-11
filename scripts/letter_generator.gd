extends RefCounted

const HISTORY_LIMIT := 16
var templates: Dictionary = {}

func _init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/letter_templates.json"))
	if parsed is Dictionary:
		templates = parsed

# Each NPC owns its history; use the least recently used candidate
# when all variants have appeared recently.
func choose(options: Array, memory: Dictionary, fallback: String) -> String:
	var valid: Array[String] = []
	for option in options:
		if option is String and not option.strip_edges().is_empty() and not valid.has(option):
			valid.append(option)
	if valid.is_empty():
		return fallback
	var recent: Array = memory.get("recent_fragments", [])
	var fresh: Array[String] = []
	for option in valid:
		if not recent.has(option):
			fresh.append(option)
	var selected: String = ""
	if not fresh.is_empty():
		selected = fresh.pick_random()
	else:
		var oldest := recent.size()
		for option in valid:
			var index := recent.rfind(option)
			if index < oldest:
				oldest = index
				selected = option
	recent.erase(selected)
	recent.append(selected)
	while recent.size() > HISTORY_LIMIT:
		recent.pop_front()
	memory["recent_fragments"] = recent
	return selected

func persona(section: String, npc: String, memory: Dictionary, fallback: String) -> String:
	return choose(templates.get(section, {}).get(npc, []), memory, fallback)

func tagged(section: String, tag: String, memory: Dictionary, fallback: String) -> String:
	return choose(templates.get(section, {}).get(tag, []), memory, fallback)

func topic(npc: String, tag: String, memory: Dictionary, fallback: String) -> String:
	return choose(templates.get("topic", {}).get(npc, {}).get(tag, []), memory, fallback)
