extends RefCounted
# Conservative cross-letter topic resolution. Never infer a preference.
const MAX_TURNS := 5
const MAX_AGE := 604800
const ANIMAL_TOPICS := ["猫"]

func resolve(analysis: Dictionary, text: String, memory: Dictionary, timestamp: int) -> Dictionary:
	var result := analysis.duplicate(true)
	result["context_topics"] = []
	if not result.topics.is_empty():
		return result
	var clean := text.strip_edges()
	if not (clean.begins_with("它") or clean.begins_with("那只")):
		return result
	var history: Array = memory.get("recent_turns", [])
	if history.is_empty():
		return result
	var last: Dictionary = history.back()
	var age := timestamp - int(last.get("time", 0))
	if age < 0 or age > MAX_AGE:
		return result
	var candidates: Array = []
	for topic in last.get("explicit_topics", []):
		if ANIMAL_TOPICS.has(topic) and not candidates.has(topic):
			candidates.append(topic)
	if candidates.size() == 1:
		result.context_topics.append(candidates[0])
	return result

func remember(memory: Dictionary, analysis: Dictionary, timestamp: int) -> void:
	var history: Array = memory.get("recent_turns", [])
	history.append({"time": timestamp, "explicit_topics": analysis.get("explicit_topics", analysis.get("topics", []) if not analysis.get("semantic_matches", {}).has("topics") else []).duplicate(), "emotions": analysis.get("emotions", []).duplicate(), "intents": analysis.get("intents", []).duplicate()})
	while history.size() > MAX_TURNS:
		history.pop_front()
	memory["recent_turns"] = history
