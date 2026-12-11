extends RefCounted

const COOLDOWN := 120
var profiles: Dictionary = {}

func _init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/npc_personality.json"))
	if parsed is Dictionary:
		profiles = parsed

func trait_value(npc: String, key: String) -> int:
	return clampi(int(profiles.get(npc, {}).get(key, 50)), 0, 100)

# State is stored per correspondent, not globally.
func snapshot(npc: String, memory: Dictionary, timestamp: int) -> Dictionary:
	var state: Dictionary = memory.get("brain", {}).duplicate(true)
	var baseline := trait_value(npc, "baseline_mood")
	var mood := clampi(int(state.get("mood", baseline)), 0, 100)
	var elapsed := maxi(0, timestamp - int(state.get("updated_at", timestamp)))
	var recovery := mini(100, int(elapsed / 60.0))
	if mood < baseline:
		mood = mini(baseline, mood + recovery)
	else:
		mood = maxi(baseline, mood - recovery)
	state["mood"] = mood
	state["affinity"] = clampi(int(state.get("affinity", mini(50, int(memory.get("count", 0)) * 2))), 0, 100)
	state["updated_at"] = maxi(timestamp, int(state.get("updated_at", timestamp)))
	return state

func receive(npc: String, memory: Dictionary, analysis: Dictionary, timestamp: int) -> void:
	var state := snapshot(npc, memory, timestamp)
	# Communication is always welcomed; sadness is never penalized.
	state.affinity = mini(100, int(state.affinity) + 2)
	if analysis.get("emotions", []).has("快乐"):
		state.mood = mini(100, int(state.mood) + 4)
	if analysis.get("intents", []).has("感谢"):
		state.mood = mini(100, int(state.mood) + 2)
	memory["brain"] = state

func utility(npc: String, memory: Dictionary, timestamp: int) -> float:
	var state := snapshot(npc, memory, timestamp)
	var score := 10.0 + trait_value(npc, "sociability") * 0.35 + int(state.affinity) * 0.3 + int(state.mood) * 0.15 + trait_value(npc, "curiosity") * 0.1
	if state.has("last_daily_at") and timestamp - int(state.last_daily_at) < COOLDOWN:
		score *= 0.1
	return maxf(1.0, score)

# Weighted lottery preserves variety; no NPC is permanently excluded.
func select_sender(names: Array, memories: Dictionary, timestamp: int, roll: float) -> String:
	if names.is_empty():
		return ""
	var weights: Array[float] = []
	var total := 0.0
	for npc in names:
		var weight := utility(str(npc), memories.get(npc, {}), timestamp)
		weights.append(weight)
		total += weight
	var remaining := clampf(roll, 0.0, 0.999999) * total
	for i in range(names.size()):
		remaining -= weights[i]
		if remaining < 0.0:
			return str(names[i])
	return str(names.back())

func mark_daily(npc: String, memory: Dictionary, timestamp: int) -> void:
	var state := snapshot(npc, memory, timestamp)
	state["last_daily_at"] = maxi(timestamp, int(state.get("last_daily_at", timestamp)))
	memory["brain"] = state

func motive(npc: String, memory: Dictionary, timestamp: int) -> String:
	var state := snapshot(npc, memory, timestamp)
	if int(state.affinity) >= 20 and trait_value(npc, "empathy") >= 70:
		return "问候"
	if trait_value(npc, "curiosity") >= 70:
		return "分享"
	return "日常"
