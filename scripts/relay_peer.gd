class_name RelayPeer
extends MultiplayerPeerExtension
## Online rooms: Godot's multiplayer over one secure WebSocket to the relay server (server/src/index.js), which
## forwards each frame to its target. Peer 1 is the host; riders only ever talk to the host, and the host relays
## between riders as usual (server relay). Frames out: [int32 target][payload]; frames in: [int32 sender][payload].

signal room_code(code: String)  # the host's new room has its code

var _ws := WebSocketPeer.new()
var _id := 0
var _status := CONNECTION_DISCONNECTED
var _target := 0
var _incoming: Array = []  # [sender, payload], oldest first
var _refusing := false
var _mode := TRANSFER_MODE_RELIABLE
var _channel := 0


## Open a new room on the server at url (ws:// or wss://). We are peer 1.
func host(url: String) -> Error:
	_id = 1
	return _open(url + "/host")


## Join the room with this code.
func join(url: String, code: String) -> Error:
	return _open(url + "/join?code=" + code.uri_encode())


func _open(url: String) -> Error:
	_ws.heartbeat_interval = 10.0  # keeps the connection alive through idle mobile networks
	var err := _ws.connect_to_url(url)
	_status = CONNECTION_CONNECTING if err == OK else CONNECTION_DISCONNECTED
	return err


## Host only: what the room list shows about this room.
func describe(room_name: String, players: int) -> void:
	if _id == 1 and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify({"info": {"name": room_name, "players": players}}))


func _poll() -> void:
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			while _ws.get_available_packet_count() > 0:
				var pkt := _ws.get_packet()
				if _ws.was_string_packet():
					_control(JSON.parse_string(pkt.get_string_from_utf8()))
				elif pkt.size() >= 4:
					_incoming.append([pkt.decode_s32(0), pkt.slice(4)])
		WebSocketPeer.STATE_CLOSED:
			_status = CONNECTION_DISCONNECTED


func _control(msg) -> void:
	if not msg is Dictionary:
		return
	if msg.has("welcome"):
		_id = int(msg.welcome.id)
		_status = CONNECTION_CONNECTED
		if msg.welcome.has("code"):
			room_code.emit(str(msg.welcome.code))
	elif msg.has("join"):
		peer_connected.emit(int(msg.join))
	elif msg.has("leave"):
		peer_disconnected.emit(int(msg.leave))


func _get_available_packet_count() -> int:
	return _incoming.size()


func _get_packet_script() -> PackedByteArray:
	return _incoming.pop_front()[1] if not _incoming.is_empty() else PackedByteArray()


func _get_packet_peer() -> int:  # asked before the packet is taken, so it describes the next one
	return _incoming[0][0] if not _incoming.is_empty() else 0


func _put_packet_script(payload: PackedByteArray) -> Error:
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_UNAVAILABLE
	var frame := PackedByteArray()
	frame.resize(4)
	frame.encode_s32(0, _target)
	frame.append_array(payload)
	return _ws.send(frame)


func _get_max_packet_size() -> int:
	return 1 << 20


func _set_target_peer(peer: int) -> void:
	_target = peer


func _get_packet_mode() -> TransferMode:
	return TRANSFER_MODE_RELIABLE  # a WebSocket is reliable and in order


func _get_packet_channel() -> int:
	return 0


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _is_server() -> bool:
	return _id == 1


func _get_unique_id() -> int:
	return _id


func _get_connection_status() -> ConnectionStatus:
	return _status


func _is_server_relay_supported() -> bool:
	return true


func _set_refuse_new_connections(enable: bool) -> void:
	_refusing = enable


func _is_refusing_new_connections() -> bool:
	return _refusing


func _disconnect_peer(_peer: int, _now: bool) -> void:
	pass  # the relay has no kick; the host simply ignores a rider it has dropped


func _close() -> void:
	_ws.close()
	_status = CONNECTION_DISCONNECTED
	_incoming.clear()
