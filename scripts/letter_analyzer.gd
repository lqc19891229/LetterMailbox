class_name LetterAnalyzer
extends RefCounted

var lexicon: Dictionary = {}
const Semantics = preload("res://scripts/letter_semantics.gd")
var semantics := Semantics.new()
const Neural = preload("res://scripts/letter_neural.gd")
var neural := Neural.new()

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

func analyze(text: String, mode: String = "hybrid") -> Dictionary:
	var result := _analyze_clause(text, "rules")
	if mode == "rules":
		return result
	var normalized := text.substr(0, 2000)
	# Only split at punctuation; keep question marks for explicit rule detection.
	for mark in ["。", "！", "？", "!", "?", "；", ";", "\n", "，", ","]:
		normalized = normalized.replace(mark, "|")
	var clauses := normalized.split("|", false)
	for clause in clauses:
		var part := _analyze_clause(clause, mode)
		for category in ["topics", "emotions", "intents"]:
			for label in part[category]:
				if not result[category].has(label):
					result[category].append(label)
					if part.semantic_matches.has(category):
						var matches: Array = result.semantic_matches.get(category, [])
						matches.append(part.semantic_matches[category])
						result.semantic_matches[category] = matches
	result["emotion"] = result.emotions[0] if not result.emotions.is_empty() else "平静"
	result["intent"] = result.intents[0] if not result.intents.is_empty() else "分享"
	return result

func _analyze_clause(text: String, mode: String) -> Dictionary:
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
	var explicit_topics := topics.duplicate()
	# Statistical fallback only for empty categories. Do not infer
	# preferences or fill emotion/intent on explicitly negated text.
	var inferred: Dictionary = {}
	var has_negation := false
	for word in lexicon.get("negations", []):
		if text.contains(word):
			has_negation = true
			break
	for category in ["topics", "emotions", "intents"]:
		var tags: Array[String] = topics if category == "topics" else (emotions if category == "emotions" else intents)
		if mode == "rules" or not tags.is_empty() or (has_negation and category != "topics"):
			continue
		var match_result := semantics.classify(text, category)
		if match_result.is_empty() and mode == "hybrid":
			match_result = neural.classify(semantics.features(text), category)
		if not match_result.is_empty() and lexicon.get(category, {}).has(match_result.label):
			tags.append(str(match_result.label))
			inferred[category] = match_result
	return {"topics": topics, "emotions": emotions, "intents": intents,
		"semantic_matches": inferred,
		"explicit_topics": explicit_topics,
		"emotion": emotions[0] if not emotions.is_empty() else "平静",
		"intent": intents[0] if not intents.is_empty() else "分享",
		"preferences": preferences}
