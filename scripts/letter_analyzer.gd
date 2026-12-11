class_name LetterAnalyzer
extends RefCounted

var lexicon: Dictionary = {}

func _init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/language.json"))
	if parsed is Dictionary:
		lexicon = parsed
	else:
		push_error("Missing or invalid language.json")

# Match a phrase only if it is not immediately negated.
func _affirmed(text: String, phrase: String) -> bool:
	var start := 0
	while start < text.length():
		var pos := text.find(phrase, start)
		if pos < 0:
			return false
		var prefix := text.substr(maxi(0, pos - 5), mini(pos, 5))
		var blocked := false
		for negation in lexicon.get("negations", []):
			if prefix.ends_with(negation):
				blocked = true
				break
		if not blocked:
			return true
		start = pos + phrase.length()
	return false

func analyze(text: String) -> Dictionary:
	var topics: Array[String] = []
	var emotions: Array[String] = []
	var intents: Array[String] = []
	var preferences: Dictionary = {}
	var topic_map: Dictionary = lexicon.get("topics", {})
	for topic in topic_map:
		for word in topic_map[topic]:
			if text.contains(word):
				topics.append(topic)
				break
	var emotion_map: Dictionary = lexicon.get("emotions", {})
	for emotion in emotion_map:
		for word in emotion_map[emotion]:
			if _affirmed(text, word):
				emotions.append(emotion)
				break
	var intent_map: Dictionary = lexicon.get("intents", {})
	for intent in intent_map:
		for word in intent_map[intent]:
			if _affirmed(text, word):
				intents.append(intent)
				break
	# Only record explicit first-person preference phrases, never mere mentions.
	var normalized := text
	for mark in ["。", "！", "？", "!", "?", "；", ";", "\n", "，", ","]:
		normalized = normalized.replace(mark, "|")
	for clause in normalized.split("|", false):
		for topic in topic_map:
			for word in topic_map[topic]:
				for polarity in ["like", "dislike"]:
					for verb in lexicon.get("preferences", {}).get(polarity, []):
						if clause.strip_edges().begins_with("我" + verb + word):
							preferences[topic] = 1 if polarity == "like" else -1
	return {"topics": topics, "emotions": emotions, "intents": intents,
		"emotion": emotions[0] if not emotions.is_empty() else "平静",
		"intent": intents[0] if not intents.is_empty() else "分享",
		"preferences": preferences}
