class_name MailStore
extends RefCounted

const PATH := "user://mailbox_save.json"
const INTERVAL := 60
const MAX_CATCHUP := 5
var data: Dictionary = {"inbox":[], "outbox":[], "pending":[], "memory":{}, "next_at":0, "stamps":[]}

func load_game() -> void:
	if FileAccess.file_exists(PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			data.merge(parsed, true)

func save_game() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))

func now() -> int:
	return int(Time.get_unix_time_from_system())

func deliver(npc: String, body: String, title: String) -> void:
	data.inbox.push_front({"npc":npc, "body":body, "title":title, "read":false, "time":now()})
	if not data.stamps.has(npc):
		data.stamps.append(npc)

func tick(ai: LetterAI) -> bool:
	var changed := false
	var t := now()
	if int(data.next_at) == 0:
		data.next_at = t + 15
		changed = true
	var count := 0
	while t >= int(data.next_at) and count < MAX_CATCHUP:
		var npc: String = LetterAI.PEOPLE.keys().pick_random()
		var memory: Dictionary = data.memory.get(npc, {"count":0, "interests":{}})
		deliver(npc, ai.daily(npc, memory), "日常来信")
		data.memory[npc] = memory
		data.next_at = int(data.next_at) + INTERVAL
		count += 1
		changed = true
	if t >= int(data.next_at):
		data.next_at = t + INTERVAL
		changed = true
	for i in range(data.pending.size() - 1, -1, -1):
		var mail: Dictionary = data.pending[i]
		if t >= int(mail.due):
			deliver(mail.npc, mail.body, "你的回信")
			data.pending.remove_at(i)
			changed = true
	if changed:
		save_game()
	return changed

func send(npc: String, text: String, ai: LetterAI) -> Dictionary:
	var memory: Dictionary = data.memory.get(npc, {"count":0, "interests":{}})
	var analysis := ai.analyze_with_context(text, memory, now())
	var body := ai.reply(npc, analysis, memory)
	memory.count = int(memory.count) + 1
	for topic in analysis.topics:
		memory.interests[topic] = int(memory.interests.get(topic, 0)) + 1
	var preferences: Dictionary = memory.get("preferences", {})
	preferences.merge(analysis.preferences, true)
	memory["preferences"] = preferences
	ai.context.remember(memory, analysis, now())
	data.memory[npc] = memory
	data.outbox.push_front({"npc":npc, "body":text, "time":now()})
	data.pending.append({"npc":npc, "body":body, "due":now()+30})
	save_game()
	return analysis
