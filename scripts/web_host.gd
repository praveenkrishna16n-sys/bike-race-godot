class_name WebHost
extends Node
## While an app hosts a Wi-Fi race, it also serves the browser version of the game on port 7080, so friends can
## open http://<this device>:7080 in any browser and join. The browser engine ships in res://web_client/
## (tools/build_all.sh copies it there); the game data are packed on the fly from this app's own copy.

const PORT := 7080
const CLIENT := "res://web_client/"
const PACK := "user://browser_game.pck"
const IDLE := 10.0  # seconds a connection may take to send its request (spare browser connections send none)
const MAX_REQUEST := 8192
const TYPES := {"html": "text/html; charset=utf-8", "js": "application/javascript", "wasm": "application/wasm", "pck": "application/octet-stream"}

var _server := TCPServer.new()  # read by the HUD to show the address while serving
var _clients: Array = []  # {tcp, request, file, head, answered, born}
var _pack_thread: Thread
var _pack_ready := false
var _pack_done := false  # packing finished, well or not


static func available() -> bool:
	return not OS.has_feature("web") and FileAccess.file_exists(CLIENT + "index.wasm")


func start() -> bool:
	if not available() or _server.is_listening():
		return _server.is_listening()
	if _server.listen(PORT) != OK:
		return false
	if not _pack_ready and _pack_thread == null:
		_pack_thread = Thread.new()
		_pack_thread.start(_build_pack)  # a few seconds of disk work: off the main thread
	return true


func stop() -> void:
	_server.stop()
	for c in _clients:
		(c.tcp as StreamPeerTCP).disconnect_from_host()
	_clients.clear()


## The address to give friends, or "" when there is no Wi-Fi address.
static func address() -> String:
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or (ip.begins_with("172.") and int(ip.split(".")[1]) in range(16, 32)):
			return "http://%s:%d" % [ip, PORT]
	return ""


## Every file of this game except the browser engine, packed the way a web export would.
func _build_pack() -> void:
	var packer := PCKPacker.new()
	if packer.pck_start(PACK) != OK:
		_pack_done = true
		return
	var stack := ["res://"]
	while not stack.is_empty():
		var dir_path: String = stack.pop_back()
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.include_hidden = true
		for sub in dir.get_directories():
			if dir_path + sub + "/" != CLIENT:
				stack.append(dir_path + sub + "/")
		for f in dir.get_files():
			packer.add_file(dir_path + f, dir_path + f)
	_pack_ready = packer.flush() == OK
	_pack_done = true


func _process(_dt: float) -> void:
	if not _server.is_listening():
		return
	while _server.is_connection_available():
		_clients.append({"tcp": _server.take_connection(), "request": PackedByteArray(), "file": null, "head": PackedByteArray(), "answered": false, "born": Time.get_ticks_msec() / 1000.0})
	for c in _clients.duplicate():
		var tcp: StreamPeerTCP = c.tcp
		tcp.poll()
		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_clients.erase(c)
			continue
		if not c.answered:
			var got := tcp.get_partial_data(tcp.get_available_bytes())
			if got[0] == OK:
				c.request.append_array(got[1])
			var text: String = c.request.get_string_from_utf8()
			if not text.contains("\r\n\r\n"):  # the request isn't all here yet
				if c.request.size() > MAX_REQUEST or Time.get_ticks_msec() / 1000.0 - c.born > IDLE:
					tcp.disconnect_from_host()
					_clients.erase(c)
				continue
			var path := text.get_slice(" ", 1).get_slice("?", 0)
			if path == "/index.pck" and not _pack_done:
				continue  # still packing the game data: hold the request open (Godot's loader doesn't retry)
			c.answered = true
			_respond(c, path)
		_send(c)


func _respond(c: Dictionary, path: String) -> void:
	var file_path := CLIENT + "index.html" if path == "/" else CLIENT + path.trim_prefix("/").get_file()
	if path == "/index.pck":
		file_path = PACK if _pack_ready else ""
	var f := FileAccess.open(file_path, FileAccess.READ) if file_path != "" and FileAccess.file_exists(file_path) else null
	if f == null:
		c.head = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_utf8_buffer()
		return
	var type: String = TYPES.get(file_path.get_extension(), "application/octet-stream")
	c.file = f
	c.head = ("HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n" % [type, f.get_length()]).to_utf8_buffer()


## Send what the connection will take this frame: the header, then the file in chunks.
func _send(c: Dictionary) -> void:
	var tcp: StreamPeerTCP = c.tcp
	for _i in 16:  # up to ~1 MB a frame per browser
		if not c.head.is_empty():
			var sent := tcp.put_partial_data(c.head)
			if sent[0] != OK or sent[1] == 0:
				return
			c.head = c.head.slice(sent[1])
			continue
		var f: FileAccess = c.file
		if f == null or f.get_position() >= f.get_length():  # all sent
			tcp.disconnect_from_host()
			_clients.erase(c)
			return
		c.head = f.get_buffer(65536)


func _exit_tree() -> void:
	stop()
	if _pack_thread:
		_pack_thread.wait_to_finish()
