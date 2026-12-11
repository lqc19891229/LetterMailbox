class_name LetterAI
extends RefCounted

const TOPICS = {"海洋": ["海边", "大海", "海洋", "灯塔"], "旅行": ["旅行", "旅游", "远方"], "工作": ["工作", "上班", "加班", "项目"], "猫": ["猫", "小猫"], "森林": ["森林", "植物", "树木"], "游戏": ["游戏", "开发"]}
const PEOPLE = {
	"威廉": {"role":"灯塔管理员", "daily":["今天我擦亮了灯塔的玻璃。", "傍晚有一艘小船经过海湾。", "海风带来了一点雨水的气息。"], "topic":{"海洋":"海湾的日落值得一看。", "旅行":"港口每天都有驶向远方的船。", "猫":"灯塔附近也有一只橘猫。", "工作":"维护灯塔也需要耐心，一件一件做就好。"}},
	"艾琳": {"role":"旅行者", "daily":["今天我走进了一座陌生的小镇。", "旅店老板送了我一杯热茶。", "我在车站买了一张旧明信片。"], "topic":{"旅行":"我喜欢旅途中那些计划之外的小发现。", "海洋":"下一站或许就是海岸。", "猫":"旅店门口有一只爱晒太阳的猫。", "游戏":"我在旅途中也喜欢玩一些小游戏。"}},
	"莉莉丝": {"role":"森林园丁", "daily":["今天森林里长出了新的蘑菇。", "我采了薄荷，准备泡茶。", "雨后的小径散发着泥土的香气。"], "topic":{"森林":"森林里的植物各有自己的生长节奏。", "猫":"花园里常有小动物来访。", "工作":"花园的工作有时也很繁琐。", "海洋":"森林深处的小河最终会流向大海。"}}
}

const Analyzer = preload("res://scripts/letter_analyzer.gd")
var analyzer := Analyzer.new()
const Context = preload("res://scripts/letter_context.gd")
var context := Context.new()
const Generator = preload("res://scripts/letter_generator.gd")
var generator := Generator.new()
const Brain = preload("res://scripts/npc_brain.gd")
var brain := Brain.new()
const Simulation = preload("res://scripts/npc_simulation.gd")
var simulation := Simulation.new()

func analyze(text: String) -> Dictionary:
	return analyzer.analyze(text)

func analyze_with_context(text: String, memory: Dictionary, timestamp: int) -> Dictionary:
	return context.resolve(analyze(text), text, memory, timestamp)

func reply(npc: String, analysis: Dictionary, memory: Dictionary) -> String:
	var p: Dictionary = PEOPLE[npc]
	var greetings := {"平静":"很高兴收到你的信。", "低落":"谢谢你愿意和我分享这些。", "疲惫":"听起来最近很辛苦，希望你能休息一下。", "孤独":"谢谢你写信告诉我此刻的感受。", "快乐":"读到你的好消息，我也很高兴。", "期待":"希望你期待的事情顺利。", "焦虑":"希望事情能够慢慢理顺。"}
	var lines: Array[String] = [generator.persona("opening", npc, memory, "远方的朋友："), generator.tagged("emotion", analysis.emotion, memory, greetings.get(analysis.emotion, "谢谢你分享最近的生活。"))]
	var responses := 0
	var active_topics: Array = analysis.topics.duplicate()
	for topic in analysis.get("context_topics", []):
		if not active_topics.has(topic):
			active_topics.append(topic)
	if not analysis.get("context_topics", []).is_empty():
		lines.append("你说的是上次提到的猫吗？希望它一切安好。")
	for topic in active_topics:
		if p.topic.has(topic):
			lines.append(generator.topic(npc, topic, memory, p.topic[topic]))
			responses += 1
			if responses >= 2:
				break
	var interests: Dictionary = memory.get("preferences", {}).duplicate()
	interests.merge(analysis.get("preferences", {}), true)
	for topic in interests:
		if int(interests[topic]) > 0 and not active_topics.has(topic) and p.topic.has(topic):
			lines.append("记得你之前说过喜欢%s。%s" % [topic, generator.topic(npc, topic, memory, p.topic[topic])])
			break
	if analysis.emotion == "平静" and analysis.intent in ["感谢", "问候", "询问", "愿望"]:
		var response := generator.tagged("intent", analysis.intent, memory, "")
		if not response.is_empty():
			lines.append(response)
	lines.append(generator.choose(p.daily, memory, "今天一切如常。"))
	lines.append(generator.persona("closing", npc, memory, "期待你的下一封信。") + "\n—— " + npc)
	return "\n\n".join(lines)

func daily(npc: String, memory: Dictionary = {}, motive: String = "日常", life: Dictionary = {}) -> String:
	var p: Dictionary = PEOPLE[npc]
	var daily_text := str(life.get("event", ""))
	if daily_text.is_empty():
		daily_text = generator.choose(p.daily, memory, "今天一切如常。")
	return "%s\n\n%s\n\n%s\n—— %s" % [generator.persona("opening", npc, memory, "远方的朋友："), daily_text, generator.persona("closing", npc, memory, "希望你今天过得顺利。") if motive == "日常" else ("想起我们的通信，特地写信问候你。" if motive == "问候" else "想把今天的小发现分享给你。"), npc]
