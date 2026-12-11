extends SceneTree

const Analyzer = preload("res://scripts/letter_analyzer.gd")
const CATEGORIES := ["topics", "emotions", "intents"]

func _initialize() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/ai_eval_cases.json"))
	if not parsed is Array or parsed.is_empty():
		printerr("Missing evaluation cases")
		quit(1)
		return
	var analyzer := Analyzer.new()
	var report: Dictionary = {}
	for mode in ["rules", "retrieval", "hybrid"]:
		var suites: Dictionary = {}
		for suite in ["heldout", "overlap"]:
			var tp := 0
			var fp := 0
			var fn := 0
			var exact := 0
			var count := 0
			var errors: Array = []
			var start := Time.get_ticks_usec()
			for row in parsed:
				if row.suite != suite:
					continue
				count += 1
				var result := analyzer.analyze(row.text, mode)
				var ok := true
				for category in CATEGORIES:
					var expected: Array = row[category]
					var predicted: Array = result[category]
					for tag in predicted:
						if expected.has(tag):
							tp += 1
						else:
							fp += 1
							ok = false
					for tag in expected:
						if not predicted.has(tag):
							fn += 1
							ok = false
				if ok:
					exact += 1
				else:
					errors.append({"text":row.text,"topics":result.topics,"emotions":result.emotions,"intents":result.intents})
			var precision := float(tp) / maxi(1, tp + fp)
			var recall := float(tp) / maxi(1, tp + fn)
			suites[suite] = {"cases":count,"exact":exact,"exact_accuracy":float(exact)/maxi(1,count),"precision":precision,"recall":recall,"f1":2.0*precision*recall/maxf(0.000001,precision+recall),"tp":tp,"fp":fp,"fn":fn,"elapsed_ms":float(Time.get_ticks_usec()-start)/1000.0,"errors":errors}
		report[mode] = suites
	print(JSON.stringify(report, "  "))
	quit(0)
