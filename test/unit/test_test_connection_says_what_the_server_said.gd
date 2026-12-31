extends GutTest

## The AI server panel's Test Connection had pieces pinned one by one (the cue, the typed fields, the
## model list, key striking) and no test pressed it against a server and read the status a player sees.
## These arms drive the real panel at a local server and judge the words on screen.

const KEY := "sk-test-Z9q8W7e6R5t4Y3u2I1o0"
# Deliberately different from the PONG requested by the panel.
const REPLY := "Hello from loopback"
const MISSING := '{"error": {"message": "model \'qwen-ghost\' not found, try pulling it first"}}'
const ECHOED := '{"error": {"message": "Bad request for key sk-test-Z9q8W7e6R5t4Y3u2I1o0 on this route"}}'

var _server: TCPServer
var _peers: Array = []
var _mode: String = "reply"
var _posts: int = 0
var _posted_model := ""


func after_each() -> void:
	_mode = "reply"
	_posts = 0
	_posted_model = ""
	for p in _peers:
		(p["peer"] as StreamPeerTCP).disconnect_from_host()
	_peers.clear()
	if _server != null:
		_server.stop()
		_server = null


func _respond(code: int, body: String) -> PackedByteArray:
	var b: PackedByteArray = body.to_utf8_buffer()
	var status: String = {200: "200 OK", 400: "400 Bad Request", 404: "404 Not Found"}.get(code, "500 Internal Server Error")
	var out: PackedByteArray = ("HTTP/1.1 %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, b.size()]).to_ascii_buffer()
	out.append_array(b)
	return out


func _answer(head: String, body: String) -> PackedByteArray:
	if head.begins_with("GET /v1/models "):
		return _respond(200, '{"data": [{"id": "served-a"}, {"id": "served-b"}], "object": "list"}')
	if not head.begins_with("POST /v1/chat/completions "):
		return _respond(404, '{}')
	_posts += 1
	var payload = JSON.parse_string(body)
	if payload is Dictionary:
		_posted_model = str(payload.get("model", ""))
	match _mode:
		"missing":
			return _respond(404, MISSING)
		"ok_echo":
			return _respond(200, '{"choices": [{"message": {"content": "Connected using this key: %s"}}]}' % KEY)
		"echoed":
			return _respond(400, ECHOED)
	return _respond(200, '{"choices": [{"message": {"content": "%s"}}]}' % REPLY)


## One poll of a tiny HTTP/1.1 server; replies are small, so a single put_data never waits on this thread's reader.
func _serve() -> void:
	if _server == null:
		return
	while _server.is_connection_available():
		_peers.append({"peer": _server.take_connection(), "buf": PackedByteArray(), "done": false})
	for p in _peers:
		if p["done"]:
			continue
		var peer: StreamPeerTCP = p["peer"]
		peer.poll()
		var n: int = peer.get_available_bytes()
		var buf: PackedByteArray = p["buf"]
		if n > 0:
			buf.append_array(peer.get_data(n)[1])
			p["buf"] = buf
		var text: String = buf.get_string_from_utf8()
		var end: int = text.find("\r\n\r\n")
		if end == -1:
			continue
		var length := 0
		for line in text.substr(0, end).split("\r\n"):
			if line.to_lower().begins_with("content-length:"):
				length = int(line.get_slice(":", 1).strip_edges())
		if buf.size() < end + 4 + length:
			continue
		peer.put_data(_answer(text.substr(0, end), text.substr(end + 4)))
		p["done"] = true


func _url() -> String:
	return "http://127.0.0.1:%d" % _server.get_local_port()


## A panel with the form filled in by hand, as a player would: OpenAI format, this server, a model and a key.
func _panel(url: String, model: String = "served-a") -> BYOKConfigPanel:
	var p := BYOKConfigPanel.new()
	add_child_autofree(p)
	p._base_url_field.text = url
	p._format_picker.select(0)
	p._model_field.text = model
	p._api_key_field.text = KEY
	return p


## Presses Test Connection and serves until the panel is done testing; the status it ends on, whole.
func _press(p: BYOKConfigPanel) -> String:
	p._test_btn.pressed.emit()
	var t0: int = Time.get_ticks_msec()
	while p._testing and Time.get_ticks_msec() - t0 < 20000:
		_serve()
		await get_tree().process_frame
	assert_false(p._testing, "the test finished inside its bound")
	assert_false(p._test_btn.disabled, "the player can test again")
	if _posts > 0:
		assert_eq(_posted_model, p._model_field.text, "the server received the model shown on the form")
	return p._status_label.tooltip_text


func _listen() -> void:
	_server = TCPServer.new()
	assert_eq(_server.listen(0, "127.0.0.1"), OK, "PRECONDITION: a local port to serve on")


func test_a_server_that_replies_is_named_with_its_reply() -> void:
	_listen()
	var p := _panel(_url())
	var said: String = await _press(p)
	assert_eq(_posts, 1, "PREMISE: the panel really sent one generation to this server")
	assert_true(said.begins_with("Status: OK"), "a server that replied reads OK: '%s'" % said)
	assert_string_contains(said, '"%s"' % REPLY, "and quotes what the server said")
	assert_string_contains(said, "served-a @ %s" % _url(), "and names the model and address that answered")


func test_the_server_models_join_the_picker() -> void:
	_listen()
	# Selecting the first entry unconditionally must fail this check.
	var p := _panel(_url(), "served-b")
	await _press(p)
	var items: Array = []
	for i in p._model_picker.item_count:
		items.append(p._model_picker.get_item_text(i))
	assert_has(items, "served-a", "a model only the server listed is offered after a good test: %s" % str(items))
	assert_eq(p._model_field.text, "served-b", "and the model the player typed is kept")


func test_a_missing_model_shows_the_server_own_reason() -> void:
	_listen()
	_mode = "missing"
	var p := _panel(_url(), "qwen-ghost")
	var said: String = await _press(p)
	assert_eq(_posts, 1, "PREMISE: the generation reached this server")
	assert_true(said.begins_with("Status: FAILED"), "a 404 reads FAILED: '%s'" % said)
	assert_string_contains(said, "HTTP 404", "with the code")
	assert_string_contains(said, "model 'qwen-ghost' not found", "and the server's own words, not a bare code")
	assert_string_contains(said, "qwen-ghost @ %s" % _url(), "and the model and address that failed")


func test_a_key_the_server_echoes_never_reaches_the_screen() -> void:
	_listen()
	_mode = "echoed"
	var p := _panel(_url())
	var said: String = await _press(p)
	assert_true(said.begins_with("Status: FAILED"), "PREMISE: the echo arrived as a failure: '%s'" % said)
	assert_string_contains(said, "Bad request for key", "PREMISE: the server's sentence reached the status, or this arm judges nothing")
	assert_false(said.contains(KEY), "the whole key is not on screen: '%s'" % said)
	assert_false(said.contains(KEY.substr(8, 10)), "nor a piece of it")
	assert_false(p._status_label.text.contains(KEY.substr(8, 10)), "nor in the trimmed text drawn on the panel")


func test_a_successful_reply_strikes_the_key_before_cutting_the_preview() -> void:
	_listen()
	_mode = "ok_echo"
	var p := _panel(_url())
	var said: String = await _press(p)
	assert_true(said.begins_with("Status: OK"), "the probe succeeded")
	assert_string_contains(said, "Connected using this key: [key]", "even a key spanning the preview boundary is hidden")
	assert_false(said.contains(KEY.left(6)), "the tooltip contains no prefix")
	assert_false(p._status_label.text.contains(KEY.left(6)), "the label contains no prefix")


func test_control_a_port_nobody_listens_on_fails_without_a_reply() -> void:
	var p := _panel("http://127.0.0.1:1")
	var said: String = await _press(p)
	assert_true(said.begins_with("Status: FAILED"), "CONTROL: nothing answering is never OK: '%s'" % said)
	assert_false(said.contains(REPLY), "CONTROL: and quotes no reply")


func test_the_surface_this_file_drives_still_exists() -> void:
	var p := BYOKConfigPanel.new()
	add_child_autofree(p)
	for f in ["_base_url_field", "_format_picker", "_model_field", "_model_picker", "_api_key_field", "_status_label", "_test_btn", "_testing"]:
		assert_true(f in p, "BYOKConfigPanel.%s is what this file drives" % f)
