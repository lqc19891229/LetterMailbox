extends RefCounted

var model: Dictionary = {}
var lookup: Dictionary = {}
var ready := false

func _init() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/neural_model.json"))
	if parsed is Dictionary:
		load_model(parsed)

func load_model(candidate: Dictionary) -> bool:
	ready = false
	model = {}
	lookup.clear()
	if int(candidate.get("version", 0)) != 1:
		return false
	for key in ["vocab", "idf", "w1", "b1", "w2", "b2", "labels"]:
		if not candidate.get(key) is Array:
			return false
	var d: int = candidate.vocab.size()
	var h: int = candidate.b1.size()
	var o: int = candidate.b2.size()
	if d < 1 or d > 10000 or h < 1 or h > 128 or o < 1 or o > 100 or candidate.idf.size() != d or candidate.w1.size() != h or candidate.w2.size() != o or candidate.labels.size() != o:
		return false
	for row in candidate.w1:
		if not row is Array or row.size() != d:
			return false
	for row in candidate.w2:
		if not row is Array or row.size() != h:
			return false
	for row in candidate.labels:
		if not row is Array or row.size() != 2:
			return false
	for i in range(d):
		lookup[str(candidate.vocab[i])] = i
	model = candidate
	ready = true
	return true

func classify(counts: Dictionary, category: String) -> Dictionary:
	if not ready or counts.is_empty():
		return {}
	var features: Dictionary = {}
	var norm := 0.0
	for gram in counts:
		if lookup.has(gram):
			var i: int = lookup[gram]
			var v := (1.0 + log(float(counts[gram]))) * float(model.idf[i])
			features[i] = v
			norm += v * v
	var coverage := float(features.size()) / float(counts.size())
	if features.size() < 2 or coverage < 0.4 or norm <= 0.0:
		return {}
	norm = sqrt(norm)
	var hidden: Array[float] = []
	for j in range(model.b1.size()):
		var z := float(model.b1[j])
		for i in features:
			z += float(model.w1[j][i]) * float(features[i]) / norm
		hidden.append(maxf(0.0, z))
	var logits: Array[float] = []
	var names: Array[String] = []
	for i in range(model.labels.size()):
		if model.labels[i][0] != category:
			continue
		var z := float(model.b2[i])
		for j in range(hidden.size()):
			z += float(model.w2[i][j]) * hidden[j]
		logits.append(z)
		names.append(str(model.labels[i][1]))
	if logits.size() < 2:
		return {}
	var peak: float = logits.max()
	var total := 0.0
	for i in range(logits.size()):
		logits[i] = exp(logits[i] - peak)
		total += logits[i]
	var best := 0.0
	var runner := 0.0
	var label := ""
	for i in range(logits.size()):
		var p := logits[i] / total
		if p > best:
			runner = best
			best = p
			label = names[i]
		elif p > runner:
			runner = p
	if best < 0.85 or best - runner < 0.25:
		return {}
	return {"label":label, "score":best, "margin":best-runner, "source":"neural"}
