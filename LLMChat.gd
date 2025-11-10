extends Control

var conversation: LLMConversation
signal conversation_done(response)

# Export vars for UI input/output
@export var inputField: TextEdit
@export var outputField: MarkdownLabel
@export var sendButton: Button
@export var UserColor: Color = Color("00ff00")
@export var LLMColor: Color = Color("8a01fc")
@export var SystemColor: Color = Color("3d3d3d")

# Export vars for LLM creation
@export_multiline var SystemPrompt: String = "You are an AI assistant named volt-llm."
@export var LLM_Url: String = "http://localhost"
@export var LLM_Port: int = 11434
@export var LLM_Model: String = "Gemma3:1b"
@export var LLM_Temperature: float = 0.2
@export var LLM_BearerToken: String = ""
@export var UserName = "User"

var isBusy: bool = false # just a helper.

func _ready():
	outputField.markdown_text = ""
	_system_message("Initializing LLM chat...")
	conversation = LLMConversation.new(LLMClient.new(LLM_Url,LLM_Port, LLM_BearerToken, LLM_Model, LLM_Temperature), SystemPrompt)
	_print_system_banner(true)
	inputField.submitted.connect(_on_button_pressed)

func _print_system_banner(withHelp: bool = false):
	_system_message("Connected to %s @ %s:%d (%s)\r\n" %[conversation.client.model, conversation.client.base_url, conversation.client.port, conversation.client.api_type])
	if withHelp:
		_system_message("Type /help for help.\r\n")
	
func _system_message(message: String = ""):
	outputField.markdown_text += "[color=%s]%s[/color]\r\n" % [ SystemColor.to_html(false), message]

func _show_usage():
	var usage: String = "Available Commands:\r\n\r\n"
	usage += "\t/help\t\t\t\t\t\t\tShow this message.\r\n"
	usage += "\t/exit\t\t\t\t\t\t\tExit this application.\r\n"
	usage += "\t/models\t\t\t\t\t\tShow a list of models supported on the connected server.\r\n"
	usage += "\t/model [model]\t\tSelect a specific model to use.\r\n"
	usage += "\t\t\t\t\t\t\t\t\t\t\t\t[i]Example: /model Gemma3:12b[/i]\r\n"
	usage += "\t/nick [name]\t\t\t\tChange your user name.\r\n"
	usage += "\t\t\t\t\t\t\t\t\t\t\t\t[i]Example: /nick Cpt. Kirk[/i]\r\n"
	_system_message(usage)
	
func _on_button_pressed() -> void:
	if inputField.text == "" or isBusy == true:
		return
	var prompt = inputField.text
	inputField.text = ""
	isBusy = true # Lock the convo. the client can handle it, but the UI will be wierd otherwise.
	if sendButton:
		sendButton.disabled = true
	
	# Prompt is either a message for the LLM or a command for the actual chat handler.
	# If it's not a chat command, so pass it to the LLM.
	if not _handle_chat_commands(prompt):
		# Update UI immediately
		outputField.markdown_text += "[color=%s]%s[/color]: %s\n\n" % [UserColor.to_html(false),UserName, prompt]
		inputField.placeholder_text = "Sending..."

		# Run blocking LLM call in background thread
		var thr = Thread.new()
		thr.start(Callable(self, "_thread_send").bind(prompt), Thread.PRIORITY_NORMAL)

		# Wait for signal with response
		var response = await conversation_done
		
		# Nuke the thread by ref 
		thr.wait_to_finish()

		# Update UI with LLM reply
		outputField.markdown_text += "[color=%s]%s[/color]: %s\n\n" % [LLMColor.to_html(false), conversation.client.model.capitalize(), response]
	
	inputField.placeholder_text = "Send a message..."
	inputField.grab_focus()
	
	isBusy = false # unlock
	if sendButton:
		sendButton.disabled = false

func _set_active_model(model: String = LLM_Model):
	if model == "":
		return
	var model_list = _get_model_list()
	var isAvailable = false
	for model_line in model_list.split("\r\n"):
		if model_line.to_lower().begins_with("\t%s " % model.to_lower()):
			isAvailable = true
			break
	if isAvailable:
		LLM_Model = model # set local
		conversation.client.model = model # set in client
		_print_system_banner()
	else:
		_system_message("Model \"%s\" not available on this server. Use /models to get a list of available models." % model)
	
func _get_model_list() -> String:
	var models = conversation.client.get_models()
	var model_list = ""
	
	if models.has("models"): # Ollama
		for model in models["models"]:
			model_list += "\t%s - %s\r\n" % [ model["name"], model["model"] ]
	elif models.has("data"): # OpenWebUI
		for model in models["data"]:
			model_list += "\t%s - %s\r\n" % [ model["name"], model["id"] ]
	return model_list
	
func _handle_chat_commands(message: String):
	var handled: bool = false
	var exit_cmd: Array = ["/exit", "/quit", "/q"]
	var help_cmd: Array = ["/help", "/h", "/?"]
	if message.begins_with("/models"):
		var models = _get_model_list()
		_system_message("Available Models:\r\n%s" % models)
		handled = true
	elif message.begins_with("/model "):
		var model = message.substr(message.find(" ") + 1)
		if model:
			_set_active_model(model)
		handled = true
	elif message.begins_with("/nick "):
		var nick = message.substr(message.find(" ") + 1)
		if nick:
			_system_message("Changed user name to %s" % nick)
			UserName = nick
		handled = true
	elif exit_cmd.has(message):
		_system_message("Bye!")
		get_tree().quit()
		handled = true
	elif help_cmd.has(message):
		_show_usage()
		handled = true
	return handled

# Worker thread: must NOT touch Nodes
func _thread_send(prompt: String) -> void:
	var response = conversation.send_with_full_context(prompt)
	call_deferred("_on_thread_response", response)

func _on_thread_response(response: String) -> void:
	emit_signal("conversation_done", response)
