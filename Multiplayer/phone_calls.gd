extends Node
## Calls between teammates on the flip phone. The relay connects them, carries the voices at any
## distance, and tells the leader's monster where the caller stands (party_relay.gd, "call").

enum Phase { IDLE, DIALING, INCOMING, TALKING }

const Screen := preload("res://Models/Phone/phone_screen.gd")
const RINGTONE := preload("res://SFX/Phone/ringtone.wav")
const RINGBACK := preload("res://SFX/Phone/ringback.wav")
const NO_ANSWER_TIME := 25.0
const EARSHOT := 15.0

var phase := Phase.IDLE
## The party member on the other end, or 0.
var other := 0
var _online: Node
var _player: CharacterBody3D
var _phone: Node3D
var _screen: Screen
var _tone: AudioStreamPlayer
var _waited := 0.0
var _refresh := 0.0


func setup(online: Node, player: CharacterBody3D) -> void:
	_online = online
	_player = player
	_phone = player.held_phone
	_screen = _phone.screen
	_tone = AudioStreamPlayer.new()
	_tone.bus = &"SFX"
	_tone.finished.connect(_tone.play)
	add_child(_tone)
	_screen.call_requested.connect(dial)
	_screen.call_accepted.connect(answer)
	_screen.call_ended.connect(hang_up)
	_phone.folded.connect(hang_up)


func is_talking_to(member: int) -> bool:
	return phase == Phase.TALKING and other == member


func dial(member: int) -> void:
	if phase != Phase.IDLE or member == Party.player_id() or not Party.members.has(member):
		return
	if _player.mental_health < Screen.CALL_SANITY:
		_screen.show_notice(_screen.call_block())
		return
	_enter(Phase.DIALING, member, Screen.Page.DIALING)
	Party.send_game("call", ["ring", member])


func answer() -> void:
	if phase == Phase.INCOMING:
		Party.send_game("call", ["answer", other])


func hang_up() -> void:
	if phase == Phase.IDLE:
		return
	Party.send_game("call", ["end", other])
	_finish("")


func receive(sender: int, action: String) -> void:
	match action:
		"ring":
			if _phone.presenting:
				Party.send_game("call", ["end", sender])  # a cutscene has the phone
				return
			_enter(Phase.INCOMING, sender, Screen.Page.INCOMING)
			_play(RINGTONE, -9.0)
			_phone.ringing = true
			_phone.notify_player("%s is calling" % name_of(sender), true)
			Controller.rumble(0.5, 0.2, 0.6)
		"ringing":
			# The other phone rings. From here on the call is paid for, answered or not.
			if phase == Phase.DIALING and sender == other:
				_player.change_mental_health(-Screen.CALL_COST)
				_play(RINGBACK, -14.0)
		"answer":
			if phase in [Phase.DIALING, Phase.INCOMING] and sender == other:
				_enter(Phase.TALKING, sender, Screen.Page.TALKING)
		"busy":
			if phase == Phase.DIALING and sender == other:
				_finish("%s can't be reached." % name_of(sender))
		"end":
			if phase != Phase.IDLE and sender == other:
				_finish("Call ended." if phase == Phase.TALKING else "No answer." if phase == Phase.DIALING else "Missed call.")


func name_of(member: int) -> String:
	return "Player %d" % (Party.members.find(member) + 1)


func _enter(next: Phase, member: int, page: int) -> void:
	phase = next
	other = member
	_waited = 0.0
	_quiet()
	_screen.other_name = name_of(member)
	_screen.show_page(page)


func _finish(message: String) -> void:
	phase = Phase.IDLE
	other = 0
	_quiet()
	_screen.show_page(Screen.Page.CALLS)
	if not message.is_empty():
		_screen.show_notice(message)
		if _phone.is_open:
			_phone.play_sound(&"hang_up")


func _quiet() -> void:
	_tone.stop()
	if _phone.ringing:
		_phone.ringing = false
		_phone.notify_player("")


func _play(sound: AudioStream, volume: float) -> void:
	_tone.stream = sound
	_tone.volume_db = volume
	_tone.play()


func _process(delta: float) -> void:
	if not _screen:
		return
	if phase == Phase.DIALING:
		_waited += delta
		if _waited > NO_ANSWER_TIME:
			hang_up()
			_screen.show_notice("No answer.")
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.4
	var contacts: Array[Dictionary] = []
	for member: int in Party.members:
		if member == Party.player_id():
			continue
		var teammate: CharacterBody3D = _online.replicas.get(member)
		var state := ""
		if not is_instance_valid(teammate) or teammate.health <= 0:
			state = "dead"
		elif teammate.global_position.distance_to(_player.global_position) > EARSHOT:
			state = "far"
		contacts.append({"id": member, "name": name_of(member), "state": state})
	if contacts != _screen.contacts:
		_screen.contacts = contacts
		_screen.queue_redraw()
