# LLMConversation.gd
# GDScript version of LLMConversation for use with LLMClient.gd
# Provides conversation management and context utilities similar to the C# version.

extends Node2D

class_name LLMConversation

var client: LLMClient
var messages: Array = []

func _init(_client: LLMClient, system_prompt: String = "You are a helpful and knowledgeable AI assistant. Provide clear, concise, and accurate responses. When appropriate, ask clarifying questions or provide examples."):
	client = _client
	messages = [
		{"role": "system", "content": system_prompt}
	]

# Sends a message to the LLM and receives a response.
# send_everything: if true, sends the full conversation context.
# assistant_only: if true, sends only system and assistant messages as context.
func send(user_content: String, send_everything: bool = false, assistant_only: bool = false) -> String:
	var prompt: Array
	if assistant_only:
		prompt = [messages[0]]
		for m in messages:
			if m["role"] == "assistant":
				prompt.append(m)
		prompt.append({"role": "user", "content": user_content})
	elif send_everything:
		prompt = messages.duplicate()
		prompt.append({"role": "user", "content": user_content})
	else:
		prompt = [
			{"role": "system", "content": messages[0]["content"]},
			{"role": "user", "content": user_content}
		]
	var reply = client.send_conversation(prompt)
	messages.append({"role": "user", "content": user_content})
	messages.append({"role": "assistant", "content": reply if reply != "" else "[NO RESPONSE]"})
	return reply

# Sends a message with the full conversation context.
func send_with_full_context(user_content: String) -> String:
	return send(user_content, true)

# Sends a message with only system and assistant messages as context.
func send_with_summary_context(user_content: String) -> String:
	return send(user_content, true)

# Saves the conversation transcript to a file (JSON format).
func save_transcript(path: String) -> void:
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(messages, "  "))
		file.close()

# Loads a conversation transcript from a file (JSON format).
func load_transcript(path: String) -> void:
	var file = FileAccess.open(path, FileAccess.READ)
	if file:
		var json = file.get_as_text()
		var loaded = JSON.parse_string(json)
		if typeof(loaded) == TYPE_ARRAY:
			messages = loaded
		file.close()
