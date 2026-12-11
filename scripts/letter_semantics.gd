extends RefCounted

const MIN_SCORE := 0.48
const MIN_MARGIN := 0.12
const MAX_CHARS := 2000
var idf: Dictionary = {}
var index: Dictionary = {}

func _init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/semantic_samples.json"))
	if parsed is Dictionary:
		build(parsed)

# Character bigrams and trigrams; punctuation breaks a sequence.
func features(text: String) -> Dictionary:
	var counts: Dictionary = {}
	var segment := ""
	for ch in text.substr(0, MAX_CHARS).to_lower():
		if ch in [" ", "\t", "\n", "\r", "。", "，", "！", "？", "；", "、", "：", ".", ",", "!", "?", ";", ":"]:
			segment = ""
			continue
		segment += ch
		if segment.length() > 3:
			segment = segment.right(3)
		for n in [2, 3]:
			if segment.length() >= n:
				var gram := segment.right(n)
				counts[gram] = int(counts.get(gram, 0)) + 1
	return counts

func vector(counts: Dictionary) -> Dictionary:
	var weighted: Dictionary = {}
	var norm := 0.0
	for gram in counts:
		if not idf.has(gram):
			continue
		var weight := (1.0 + log(float(counts[gram]))) * float(idf[gram])
		weighted[gram] = weight
		norm += weight * weight
	if norm > 0.0:
		norm = sqrt(norm)
		for gram in weighted:
			weighted[gram] = float(weighted[gram]) / norm
	return weighted

func build(samples: Dictionary) -> void:
	idf.clear()
	index.clear()
	var docs: Array[Dictionary] = []
	var df: Dictionary = {}
	for category in ["topics", "emotions", "intents"]:
		var labels: Dictionary = samples.get(category, {})
		for label in labels:
			for phrase in labels[label]:
				var counts := features(str(phrase))
				if counts.is_empty():
					continue
				docs.append({"category":category, "label":label, "counts":counts})
				for gram in counts:
					df[gram] = int(df.get(gram, 0)) + 1
	for gram in df:
		idf[gram] = log((1.0 + docs.size()) / (1.0 + int(df[gram]))) + 1.0
	for doc in docs:
		var rows: Array = index.get(doc.category, [])
		rows.append({"label":doc.label, "vector":vector(doc.counts)})
		index[doc.category] = rows

func cosine(a: Dictionary, b: Dictionary) -> float:
	var score := 0.0
	for gram in a:
		score += float(a[gram]) * float(b.get(gram, 0.0))
	return clampf(score, 0.0, 1.0)

func classify(text: String, category: String) -> Dictionary:
	var counts := features(text)
	var query := vector(counts)
	if query.size() < 2:
		return {}
	# Penalize queries dominated by unseen character features.
	var coverage := float(query.size()) / float(maxi(1, counts.size()))
	if coverage < 0.25:
		return {}
	var scores: Dictionary = {}
	for row in index.get(category, []):
		var score := cosine(query, row.vector) * sqrt(coverage)
		scores[row.label] = maxf(float(scores.get(row.label, 0.0)), score)
	var best := ""
	var top := 0.0
	var runner := 0.0
	for label in scores:
		var score := float(scores[label])
		if score > top:
			runner = top
			top = score
			best = str(label)
		elif score > runner:
			runner = score
	if top < MIN_SCORE or top - runner < MIN_MARGIN:
		return {}
	return {"label":best, "score":top, "margin":top-runner}
