extends Node

const PORT := 24842
const LIMIT := 4
const MAX_PACKET := 1600
const MAX_START_PACKET := 48 * 1024
const VOICE_BYTES := 640
## A connection that joins no room is dropped, so nobody can hold all the places.
const IDLE_LIMIT := 10000
## High enough for everything that piles up while a leader's PC loads a chapter.
const PACKETS_PER_SECOND := 5000
const VOICE_RANGE := 15.0
const MENU := "res://UI/main_menu.tscn"
enum Chapter { BABA_ROGA, DREKAVAC, KARAKUNDZULA, SERBIAN_DANCING_LADY }
const CHAPTERS := [
	"res://baba_roga.tscn", "res://Drekavac.tscn",
	"res://Karakundzula.tscn", "res://SerbianDancingLady.tscn",
]
const EXITS := {
	Chapter.BABA_ROGA: Chapter.DREKAVAC,
	Chapter.DREKAVAC: Chapter.KARAKUNDZULA,
	Chapter.KARAKUNDZULA: Chapter.SERBIAN_DANCING_LADY,
}

var peer := ENetMultiplayerPeer.new()
## Which connection reaches each player: `peer`, or the one from `carry`.
var carriers: Dictionary = {}
var _steam: MultiplayerPeer
var rooms: Dictionary = {}
var membership: Dictionary = {}
var request_at: Dictionary = {}
## When each connection without a room last had one, or connected.
var idle_since: Dictionary = {}
var packet_count: Dictionary = {}
var count_until := 0
var random := Crypto.new()


func listen(address: String, port: int) -> Error:
	peer.set_bind_ip(address)
	var result := peer.create_server(port, 64)
	if result == OK:
		peer.peer_connected.connect(_arrive.bind(peer))
		peer.peer_disconnected.connect(_depart)
	return result


## Also takes players who come in over Steam. They share rooms with everyone on `peer`.
func carry(steam: MultiplayerPeer) -> void:
	_steam = steam
	steam.peer_connected.connect(_arrive.bind(steam))
	steam.peer_disconnected.connect(_depart)


func carries_steam() -> bool:
	return _steam != null


func _arrive(id: int, carrier: MultiplayerPeer) -> void:
	carriers[id] = carrier
	idle_since[id] = Time.get_ticks_msec()
	if carrier == peer:
		# Chapter loading can delay acknowledgements. Restore the send rate quickly once peers respond again.
		peer.get_peer(id).throttle_configure(2000, 8, 1)


func _process(_delta: float) -> void:
	_read(peer)
	if _steam:
		_read(_steam)
	_drop_idle()


func _read(carrier: MultiplayerPeer) -> void:
	carrier.poll()
	for _packet in mini(carrier.get_available_packet_count(), 512):
		var sender := carrier.get_packet_peer()
		var bytes := carrier.get_packet()
		if carriers.get(sender) != carrier:
			continue  # Steam can still hand over packets from a player who has gone
		packet_count[sender] = int(packet_count.get(sender, 0)) + 1
		if packet_count[sender] > PACKETS_PER_SECOND:
			if packet_count[sender] == PACKETS_PER_SECOND + 1:
				_drop(sender)
			continue
		if bytes.size() > MAX_START_PACKET:
			continue
		var data: Variant = bytes_to_var(bytes)
		if data is Array and not data.is_empty() and data[0] is String:
			if bytes.size() <= MAX_PACKET or data[0] == "start":
				_receive(sender, data)


func _drop_idle() -> void:
	var now := Time.get_ticks_msec()
	if now >= count_until:
		count_until = now + 1000
		packet_count.clear()
		for id: int in idle_since.keys():
			if now - int(idle_since[id]) > IDLE_LIMIT:
				_drop(id)


func _drop(id: int) -> void:
	var carrier: MultiplayerPeer = carriers.get(id)
	_depart(id)
	if carrier:
		carrier.disconnect_peer(id)


func _receive(sender: int, data: Array) -> void:
	var command: String = data[0]
	var code: String = membership.get(sender, "")
	var now := Time.get_ticks_msec()
	if command in ["create", "join"]:
		if not code.is_empty() or now < int(request_at.get(sender, 0)):
			return
		request_at[sender] = now + 700
		if command == "create":
			var number := random.generate_random_bytes(4).decode_u32(0) % 1000000
			code = "%06d" % number
			while rooms.has(code):
				number = (number + 1) % 1000000
				code = "%06d" % number
			rooms[code] = {"members": [], "chapter": -1, "epoch": 0, "positions": {}, "voice_at": {}, "calls": {}}
		elif data.size() != 2 or not data[1] is String or not rooms.has(data[1]):
			_tell(sender, ["error", "Room code not found."])
			return
		else:
			code = data[1]
		var room: Dictionary = rooms[code]
		if room.chapter >= 0:
			_tell(sender, ["error", "That game has already started."])
			return
		if room.members.size() >= LIMIT:
			_tell(sender, ["error", "That party already has four players."])
			return
		room.members.append(sender)
		membership[sender] = code
		idle_since.erase(sender)
		_broadcast(room, ["party", code, room.members])
		return
	if code.is_empty():
		return
	if command == "leave":
		_leave_room(sender)
		idle_since[sender] = now
		_tell(sender, ["closed", "You left the party."])
		return
	var room: Dictionary = rooms[code]
	var leader: int = room.members[0]
	if sender == leader and command in ["start", "advance", "retry"]:
		var chapter: int = room.chapter
		# A second press at the exit still names the chapter that was left, so it counts once.
		if command != "start" and (data.size() != 2 or data[1] != room.epoch):
			return
		if command == "start" and chapter == -1:
			if data.size() == 1:
				_load(room, 0)
			elif data.size() == 3 and data[1] is int and data[1] in range(CHAPTERS.size()) and data[2] is Dictionary:
				_load(room, data[1], data[2])
		elif command == "advance" and EXITS.has(chapter):
			_load(room, EXITS[chapter])
		elif command == "retry" and chapter >= 0:
			_load(room, chapter)
		return
	if room.chapter < 0 or data.size() < 3 or data[1] != room.epoch:
		return
	var payload: Variant = data[2]
	match command:
		"pose":
			if not is_pose(payload):
				return
			var pose: Transform3D = payload[0]
			room.positions[sender] = pose.origin if payload[7] else Vector3.INF
			if not payload[7]:
				_end_call(room, sender, true)
			_broadcast(room, ["pose", room.epoch, sender, payload], sender, 1)
		"voice":
			if payload is PackedByteArray and payload.size() == VOICE_BYTES:
				_voice(room, sender, payload, now)
		"call":
			if payload is Array and payload.size() == 2 and payload[0] is String and payload[1] is int:
				_call(room, sender, payload[0], payload[1])
		"progress":
			# Anyone can move a shared objective along: [kind, ...] (online_chapter.gd, _apply_progress).
			if payload is Array and payload.size() in range(1, 6) and payload[0] is String:
				_broadcast(room, [command, room.epoch, sender, payload], sender)
		"interact", "hold", "observe", "struggle":
			if command in ["interact", "hold"] and payload is String and payload.length() <= 256:
				_tell(leader, [command, room.epoch, sender, payload])
			elif command == "observe" and payload is String and payload in ["like", "middle", "hammer"]:
				_broadcast(room, [command, room.epoch, sender, payload], sender)
			elif command == "struggle" and payload is int and payload in [-1, 1]:
				_tell(leader, [command, room.epoch, sender, payload])
		"world", "shared":
			if sender == leader and payload is Array:
				_broadcast(room, [command, room.epoch, sender, payload], sender, 1 if command == "world" else 0)
		"battle", "drag":
			if sender == leader and payload is Array and payload.size() == 2 and room.members.has(payload[0]):
				_tell(payload[0], [command, room.epoch, sender, payload[1]], 1 if command == "drag" else 0)


func _voice(room: Dictionary, sender: int, voice: PackedByteArray, now: int) -> void:
	var position: Vector3 = room.positions.get(sender, Vector3.INF)
	if not position.is_finite() or now < int(room.voice_at.get(sender, 0)):
		return
	room.voice_at[sender] = maxi(now - 80, int(room.voice_at.get(sender, now))) + 17
	if now >= int(room.get("noise_%d" % sender, 0)):
		var energy := 0.0
		for offset in range(0, voice.size(), 8):
			energy += absf(voice.decode_s16(offset))
		if energy / (voice.size() / 8.0) >= 330.0:
			room["noise_%d" % sender] = now + 400
			_tell(room.members[0], ["noise", room.epoch, sender, position])
	var call: Dictionary = room.calls.get(sender, {})
	for recipient: int in room.members:
		var listener: Vector3 = room.positions.get(recipient, Vector3.INF)
		if recipient == sender or not listener.is_finite():
			continue
		var on_the_line: bool = call.get("other", 0) == recipient and call["live"]
		if on_the_line or position.distance_squared_to(listener) <= VOICE_RANGE * VOICE_RANGE:
			_tell(recipient, ["voice", room.epoch, sender, voice], 2)


## Phone calls. A member is in `room.calls` from the first ring until either side hangs up.
func _call(room: Dictionary, sender: int, action: String, other: int) -> void:
	var calls: Dictionary = room.calls
	match action:
		"ring":
			var position: Vector3 = room.positions.get(sender, Vector3.INF)
			if not position.is_finite() or other == sender or not room.members.has(other):
				return
			if calls.has(sender) or calls.has(other) or not room.positions.get(other, Vector3.INF).is_finite():
				_tell(sender, ["call", room.epoch, other, "busy"])
				return
			calls[sender] = {"other": other, "live": false, "caller": true}
			calls[other] = {"other": sender, "live": false, "caller": false}
			_tell(sender, ["call", room.epoch, other, "ringing"])
			_tell(other, ["call", room.epoch, sender, "ring"])
			# Whoever dials gives their exact place away, answered or not.
			_tell(room.members[0], ["alarm", room.epoch, sender, position])
		"answer":
			var call: Dictionary = calls.get(sender, {})
			if call.is_empty() or call.other != other or call.caller or call.live:
				return
			call.live = true
			calls[other].live = true
			_tell(sender, ["call", room.epoch, other, "answer"])
			_tell(other, ["call", room.epoch, sender, "answer"])
		"end":
			_end_call(room, sender)


## `tell_both` when neither side asked for it. A side that hung up already knows.
func _end_call(room: Dictionary, member: int, tell_both := false) -> void:
	var call: Dictionary = room.calls.get(member, {})
	if call.is_empty():
		return
	room.calls.erase(member)
	room.calls.erase(call.other)
	_tell(call.other, ["call", room.epoch, member, "end"])
	if tell_both:
		_tell(member, ["call", room.epoch, call.other, "end"])


func _load(room: Dictionary, chapter: int, shared: Dictionary = {}) -> void:
	room.chapter = chapter
	room.epoch += 1
	room.positions.clear()
	room.voice_at.clear()
	room.calls.clear()
	var packet := ["load", chapter, room.epoch]
	if not shared.is_empty():
		packet.append(shared)
	_broadcast(room, packet)


func _depart(sender: int) -> void:
	carriers.erase(sender)
	_leave_room(sender)


func _leave_room(sender: int) -> void:
	request_at.erase(sender)
	idle_since.erase(sender)
	var code: String = membership.get(sender, "")
	if code.is_empty():
		return
	membership.erase(sender)
	var room: Dictionary = rooms[code]
	var leader_left: bool = room.members[0] == sender
	_end_call(room, sender)
	room.members.erase(sender)
	room.positions.erase(sender)
	room.voice_at.erase(sender)
	room.erase("noise_%d" % sender)
	if leader_left:
		for recipient: int in room.members:
			membership.erase(recipient)
			idle_since[recipient] = Time.get_ticks_msec()
			_tell(recipient, ["closed", "The party leader left the game."])
		rooms.erase(code)
	else:
		_broadcast(room, ["party", code, room.members])


func _broadcast(room: Dictionary, data: Array, exclude := 0, channel := 0) -> void:
	for recipient: int in room.members:
		if recipient != exclude:
			_tell(recipient, data, channel)


func _tell(recipient: int, data: Array, channel := 0) -> void:
	if carriers.has(recipient):
		send(carriers[recipient], recipient, data, channel)


static func send(target: MultiplayerPeer, recipient: int, data: Array, channel := 0) -> void:
	var bytes := var_to_bytes(data)
	var limit := MAX_START_PACKET if data[0] in ["start", "load"] else MAX_PACKET
	if bytes.size() > limit:
		return
	target.set_target_peer(recipient)
	target.transfer_channel = channel
	# Steam would send "unreliable ordered" as reliable, and voice and movement would pile up behind a lost packet.
	var realtime := MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED if target is ENetMultiplayerPeer else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	target.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if channel == 0 else realtime
	target.put_packet(bytes)


## Checks what a player says about where they stand and what they hold. The held item came last,
## so games without it still send eleven values. Whether the item exists is for the receiving
## game to say, because the public relay is built from this file alone (Build-CloudRelay.ps1).
static func is_pose(payload: Variant) -> bool:
	if not payload is Array or payload.size() not in [11, 12] or not payload[0] is Transform3D:
		return false
	var pose: Transform3D = payload[0]
	if not pose.is_finite() or pose.origin.length_squared() > 100000000.0 or not payload[1] is float:
		return false
	if not payload[2] is bool or not payload[3] is bool or not payload[4] is bool or not payload[5] is int or not payload[6] is float or not payload[7] is bool:
		return false
	if not is_finite(payload[1]) or not is_finite(payload[6]) or payload[5] not in range(-1, 3):
		return false
	if not payload[8] is int or payload[8] not in [0, 1, 2] or not payload[9] is bool or not payload[10] is bool:
		return false
	return payload.size() == 11 or (payload[11] is StringName and payload[11].length() <= 32)
