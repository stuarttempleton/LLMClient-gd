# LLMClient.gd
# A GDScript version of LLMClient for interacting with LLM APIs (Ollama, OpenWebUI, etc.)
# Uses Godot's built-in HTTPRequest and JSON APIs.

extends RefCounted

class_name LLMClient

var base_url := "http://localhost:11434"
var port := 11434
var model := "Gemma3:1b"
var temperature := 0.2
var bearer_token := ""
var api_type := "unknown"
var endpoints := {}
var json = JSON.new()
var http = HTTPClient.new()

func _init(_base_url: String = "http://localhost", _port: int = 11434, _token: String = "", _model: String = "Gemma3:1b", _temperature: float = 0.2):
	base_url = _base_url.rstrip("/")
	port = _port
	model = _model
	temperature = _temperature
	bearer_token = _token
	endpoints = {}
	_detect_api_type()

func _detect_api_type():
	var response
	# Try OpenWebUI
	if (bearer_token != ""):
		var models_url = "/api/models"
		response = _http_get(models_url, true)
		if response and response["status"] == 200:
			var json_err = json.parse(response["body"])
			if json_err == OK:
				var result = json.data
				if result.has("data") or result.has("choices"):
					api_type = "openwebui"
					endpoints = {
						"models": "/api/models",
						"chat": "/api/chat/completions"
					}
					return
	
	# Try Ollama
	var tags_url = "/api/tags"
	response = _http_get(tags_url, true)
	if response and response["status"] == 200:
		var json_err = json.parse(response["body"])
		if json_err == OK:
			var result = json.data
			if result.has("models"):
				api_type = "ollama"
				endpoints = {
					"models": "/api/tags",
					"chat": "/api/chat"
				}
				return
	# Unknown API
	api_type = "unknown"
	endpoints = {
		"models": "/api/models",
		"chat": "/api/chat/completions"
	}

func get_models() -> Dictionary:
	var models_endpoint = endpoints.get("models", "/api/models")
	var response = _http_get(models_endpoint, true)
	if response and response["status"] == 200:
		var json_err = json.parse(response["body"])
		if json_err == OK:
			return json.data
		else:
			push_error("JSON parse error: %s" % json.get_error_message())
			return {}
	return {}

func send_prompt(prompt: String, system_prompt: String = "You are a helpful and knowledgable AI assistant.") -> String:
	var messages = [
		{"role": "system", "content": system_prompt},
		{"role": "user", "content": prompt}
	]
	var payload = {
		"model": model,
		"messages": messages,
		"temperature": temperature,
		"stream": false
	}
	var chat_endpoint = endpoints.get("chat", "/api/chat/completions")
	return _post_and_extract_content(chat_endpoint, payload)

func send_conversation(messages: Array) -> String:
	var payload = {
		"model": model,
		"messages": messages,
		"temperature": temperature,
		"stream": false
	}
	var chat_endpoint = endpoints.get("chat", "/api/chat/completions")
	return _post_and_extract_content(chat_endpoint, payload)

func _http_get(url: String, use_auth: bool = false) -> Dictionary:
	_connect_if_not_connected()
	#var headers = ["Accept: application/json"]
	var headers = ["Content-Type: application/json"]
	if use_auth and bearer_token != "":
		headers.append("Authorization: Bearer %s" % bearer_token)
	var err = http.request(HTTPClient.METHOD_GET, url, headers)
	if err != OK:
		push_error("HTTP GET failed: %s" % err)
		return {}
	# Wait for completion (synchronously for simplicity)
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		OS.delay_msec(10)
	
	var body = _get_body_as_string()
	return {"status": http.get_response_code(), "body": body}

func _get_body_as_string():
	if http.has_response():
		var rb = PackedByteArray() # Array that will hold the data.
		while http.get_status() == HTTPClient.STATUS_BODY:
			http.poll()
			var chunk = http.read_response_body_chunk()
			if chunk.size() == 0:
				OS.delay_msec(10)
			else:
				rb = rb + chunk # Append to read buffer.
		var text = rb.get_string_from_ascii()
		return text
	else:
		return ""
	
func _post_and_extract_content(url: String, payload: Dictionary) -> String:
	_connect_if_not_connected()
	var headers = ["Content-Type: application/json"]
	if bearer_token != "":
		headers.append("Authorization: Bearer %s" % bearer_token)
	var json_payload = JSON.stringify(payload)
	var err = http.request(HTTPClient.METHOD_POST, url, headers, json_payload)
	if err != OK:
		push_error("HTTP POST failed: %s" % err)
		return ""
	
	# Wait for completion (synchronously for simplicity)
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		OS.delay_msec(10)
	
	if http.get_response_code() == 200:
		var body = _get_body_as_string()
		var json_err = json.parse(body)
		if json_err == OK:
			return _extract_content(json.data)
		else:
			push_error("JSON parse error: %s" % json.get_error_message())
			return ""
	else:
		return "Failure: %d\r\n%s" % [http.get_response_code(), url]

func _extract_content(result: Dictionary) -> String:
	if result.has("choices") and result["choices"] is Array and result["choices"].size() > 0:
		return str(result["choices"][0].get("message", {}).get("content", ""))
	if result.has("message"):
		return str(result["message"].get("content", ""))
	push_warning("Unexpected JSON structure.")
	return ""
	
func _connect_if_not_connected():
	# OpenWebUI requires fresh connections regardless, but Ollama can re-use them.
	if http.get_status() == HTTPClient.STATUS_CONNECTED and api_type != "openwebui":
		return true
	# Let's set up the connection
	var err = 0
	err = http.connect_to_host(base_url, port) # Connect to host/port.
	assert(err == OK) # Make sure connection is OK.
	# Wait until resolved and connected.
	while http.get_status() == HTTPClient.STATUS_CONNECTING or http.get_status() == HTTPClient.STATUS_RESOLVING:
		http.poll()
		OS.delay_msec(10)
	return http.get_status() == HTTPClient.STATUS_CONNECTED
