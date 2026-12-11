extends SceneTree

const AI = preload("res://scripts/letter_ai.gd")
var failures := 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + label)
	else:
		print("PASS: " + label)

func _initialize() -> void:
	var ai := AI.new()
	var a := ai.analyze("我不开心，最近工作很累，想去海边旅行。")
	check(a.emotions.has("低落") and a.emotions.has("疲惫") and not a.emotions.has("快乐"), "multiple emotions and negation")
	check(a.topics.has("工作") and a.topics.has("海洋") and a.topics.has("旅行"), "multiple topics")
	check(a.intents.has("愿望"), "wish")
	a = ai.analyze("我喜欢猫。")
	check(a.preferences.get("猫", 0) == 1, "explicit preference")
	a = ai.analyze("我不喜欢猫。")
	check(a.preferences.get("猫", 0) == -1, "negative preference")
	a = ai.analyze("朋友喜欢猫。")
	check(a.preferences.is_empty(), "third person not saved")
	a = ai.analyze("今天不累，也不开心。")
	check(not a.emotions.has("快乐"), "negative happy")
	a = ai.analyze("你好，谢谢你。你那里怎么样？")
	check(a.intents.has("询问") and a.intents.has("感谢") and a.intents.has("问候"), "multiple intents")
	for npc in AI.PEOPLE:
		check(not ai.reply(npc, a, {}).is_empty(), "reply: " + npc)
	var memory: Dictionary = {}
	ai.context.remember(memory, ai.analyze("我养了一只猫。"), 100)
	a = ai.analyze_with_context("它今天生病了。", memory, 200)
	check(a.context_topics.has("猫") and a.preferences.is_empty(), "context without preference inference")
	check(ai.reply("威廉", a, memory).contains("上次提到的猫"), "context reaches reply")
	check(ai.analyze_with_context("它今天生病了。", {}, 200).context_topics.is_empty(), "no cross-NPC memory")
	check(ai.analyze_with_context("它今天生病了。", memory, 700000).context_topics.is_empty(), "expired context")
	check(ai.analyze_with_context("它让我想去旅行。", memory, 200).context_topics.is_empty(), "explicit topic wins")
	for i in range(10):
		ai.context.remember(memory, ai.analyze("你好"), 300 + i)
	check(memory.recent_turns.size() == 5, "bounded memory")
	var fragments: Dictionary = {}
	var first := ai.generator.choose(["甲", "乙"], fragments, "")
	var second := ai.generator.choose(["甲", "乙"], fragments, "")
	var third := ai.generator.choose(["甲", "乙"], fragments, "")
	check(first != second and first == third, "fragment rotation and exhaustion")
	check(ai.generator.choose([], fragments, "备用") == "备用", "empty template fallback")
	for i in range(30):
		ai.generator.choose([str(i)], fragments, "")
	check(fragments.recent_fragments.size() == 16, "fragment history bounded")
	var other: Dictionary = {}
	ai.generator.choose(["独立"], other, "")
	check(not fragments.recent_fragments.has("独立"), "independent fragment history")
	var daily_memory: Dictionary = {}
	check(ai.daily("威廉", daily_memory) != ai.daily("威廉", daily_memory), "daily letter variety")
	check(not ai.reply("威廉", ai.analyze("我不喜欢猫。"), {"preferences":{"猫":1}}).contains("记得你之前说过喜欢猫"), "preference correction")
	var brain_memory: Dictionary = {}
	var initial := ai.brain.utility("威廉", brain_memory, 1000)
	ai.brain.receive("威廉", brain_memory, ai.analyze("今天很开心，谢谢你。"), 1000)
	check(int(brain_memory.brain.affinity) == 2, "affinity increases")
	check(ai.brain.utility("威廉", brain_memory, 1000) > initial, "communication utility increases")
	var before_daily := ai.brain.utility("威廉", brain_memory, 1000)
	ai.brain.mark_daily("威廉", brain_memory, 1000)
	check(ai.brain.utility("威廉", brain_memory, 1001) < before_daily, "recent sender cooldown")
	check(ai.brain.utility("威廉", brain_memory, 1120) > ai.brain.utility("威廉", brain_memory, 1001), "cooldown expires")
	check(int(ai.brain.snapshot("威廉", brain_memory, 1600).mood) == ai.brain.trait_value("威廉", "baseline_mood"), "mood recovers")
	check(ai.brain.select_sender(["威廉", "艾琳"], {}, 1000, 0.0) == "威廉", "weighted selection lower boundary")
	check(ai.brain.select_sender(["威廉", "艾琳"], {}, 1000, 1.0) == "艾琳", "weighted selection upper boundary")
	check(ai.brain.snapshot("艾琳", {}, 1000).affinity == 0, "independent NPC state")
	check(ai.daily("艾琳", {}, "分享").contains("小发现分享给你"), "motive reaches letter")
	check(ai.brain.snapshot("威廉", brain_memory, 900).updated_at == 1000, "clock rollback")
	var sim = ai.simulation
	check(sim.snapshot("威廉", 0).activity == "休息", "midnight activity")
	check(sim.snapshot("威廉", 9 * 3600).activity == "维护灯塔", "schedule boundary")
	check(sim.snapshot("艾琳", 9 * 3600).activity == "旅行", "independent schedule")
	check(sim.snapshot("威廉", 86400).activity == "休息", "day rollover")
	var life_memory: Dictionary = {}
	var life := sim.observe("威廉", life_memory, 9 * 3600)
	sim.observe("威廉", life_memory, 9 * 3600 + 60)
	check(life_memory.life.log.size() == 1, "same slot deduplicated")
	check(ai.daily("威廉", {}, "日常", life).contains(life.event), "activity event reaches letter")
	for day in range(1, 30):
		sim.observe("威廉", life_memory, day * 86400)
	check(life_memory.life.log.size() == 12, "bounded offline log")
	var last_slot: String = life_memory.life.last_slot
	sim.observe("威廉", life_memory, 0)
	check(life_memory.life.last_slot == last_slot, "no rollback of life log")
	check(sim.select_sender(ai.brain, ["威廉", "艾琳"], {}, 0, 0.0) == "威廉", "simulation weighted selection")
	check(sim.snapshot("未知", 0).activity == "日常", "unknown NPC fallback")
	var semantic = ai.analyzer.semantics
	check(semantic.features("甲乙。丙丁").has("甲乙") and not semantic.features("甲乙。丙丁").has("乙丙"), "ngram punctuation boundary")
	var vec: Dictionary = semantic.vector(semantic.features("心里七上八下"))
	check(absf(semantic.cosine(vec, vec) - 1.0) < 0.001, "normalized cosine")
	check(semantic.classify("心里七上八下", "emotions").get("label", "") == "焦虑", "sample retrieval")
	check(ai.analyze("心里七上八下").emotions.has("焦虑"), "hybrid fallback integration")
	check(ai.analyze("我不再心里七上八下").emotions.is_empty(), "negation blocks fallback")
	check(ai.analyze("今天很开心").emotions.has("快乐"), "explicit rule priority")
	check(semantic.classify("甲乙丙丁戊己庚辛", "emotions").is_empty(), "out of vocabulary rejection")
	check(ai.analyze("小家伙喵喵叫").preferences.is_empty(), "no inferred preference")
	check(semantic.classify("", "topics").is_empty(), "empty input")
	var custom = AI.new().analyzer.semantics
	custom.build({"emotions":{"甲":["春风吹过"],"乙":["春风吹过"]}})
	check(custom.classify("春风吹过", "emotions").is_empty(), "ambiguous match rejection")
	check(ai.analyzer.neural.ready, "neural model loaded")
	check(ai.analyzer.neural.classify(semantic.features("心里七上八下"), "emotions").get("label", "") == "焦虑", "neural known sample")
	check(ai.analyzer.neural.classify(semantic.features("甲乙丙丁戊己庚辛"), "topics").is_empty(), "neural OOV rejection")
	check(ai.analyzer.neural.classify({}, "emotions").is_empty(), "neural empty rejection")
	check(ai.analyze("我不再心里七上八下").emotions.is_empty(), "hybrid neural negation protection")
	var bad_model = AI.new().analyzer.neural
	check(not bad_model.load_model({"version":1}) and not bad_model.ready, "invalid model fallback")
	var mixed := ai.analyze("我很累，但是心里乐开了花。")
	check(mixed.emotions.has("疲惫") and mixed.emotions.has("快乐"), "clause-level mixed emotions")
	mixed = ai.analyze("我不开心，心里七上八下。")
	check(mixed.emotions.has("低落") and mixed.emotions.has("焦虑") and not mixed.emotions.has("快乐"), "negation scoped to clause")
	mixed = ai.analyze("我喜欢猫，浪花拍打礁石。")
	check(mixed.topics.has("海洋") and mixed.explicit_topics.has("猫") and not mixed.explicit_topics.has("海洋"), "explicit versus inferred topic")
	var mixed_memory: Dictionary = {}
	ai.context.remember(mixed_memory, mixed, 100)
	check(mixed_memory.recent_turns[0].explicit_topics == ["猫"], "only explicit topics in context")
	check(ai.analyzer.analyze("心里七上八下", "rules").emotions.is_empty(), "rules baseline")
	check(ai.analyzer.analyze("心里七上八下", "retrieval").emotions.has("焦虑"), "retrieval baseline")
	quit(1 if failures else 0)
