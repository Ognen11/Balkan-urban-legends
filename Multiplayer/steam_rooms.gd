extends RefCounted
## Lists and finds rooms through Steam lobbies, and makes the connections that carry them.
## Steam is looked up by name, so the game also runs without the add-on or the Steam client.
## Connect only methods to its signals: a lambda there crashes the game when it closes.

signal listing_failed

## TEST ONLY: 480 is Valve's public test game. Put our own app ID here before release.
const APP_ID := 480
## Every developer testing with 480 shares one lobby list, so this picks out our rooms.
## Raise the number whenever two versions can no longer play together.
const GAME := "balkan-urban-legends-1"

var _steam: Object
var _code := ""
var _lobby := 0


## Returns what is wrong, or "" once Steam is ready.
func start() -> String:
	if _steam:
		return "" if _steam.loggedOn() else "Steam is offline."
	if not Engine.has_singleton("Steam") or not ClassDB.class_exists("SteamMultiplayerPeer"):
		return "This copy of the game has no Steam support."
	var steam := Engine.get_singleton("Steam")
	if steam.steamInitEx(APP_ID, true).status != steam.STEAM_API_INIT_RESULT_OK:
		return "Steam is not running."
	_steam = steam
	_steam.initRelayNetworkAccess()
	_steam.lobby_created.connect(_on_lobby_created)
	return "" if _steam.loggedOn() else "Steam is offline."


func my_id() -> int:
	return _steam.getSteamID()


## Null if Steam refuses.
func open_host() -> MultiplayerPeer:
	var peer: Variant = ClassDB.instantiate("SteamMultiplayerPeer")
	return peer if peer.create_host() == OK else null


## Null if Steam refuses.
func connect_to(host: int) -> MultiplayerPeer:
	var peer: Variant = ClassDB.instantiate("SteamMultiplayerPeer")
	return peer if peer.create_client(host) == OK else null


## Lets other players find this PC under the room code.
func list_room(code: String) -> void:
	unlist_room()
	_code = code
	_steam.createLobby(_steam.LOBBY_TYPE_PUBLIC, 4)


func unlist_room() -> void:
	_code = ""
	if _lobby:
		_steam.leaveLobby(_lobby)
		_lobby = 0


func _on_lobby_created(result: int, lobby: int) -> void:
	if result != 1:
		if not _code.is_empty():
			listing_failed.emit()
		return
	if _code.is_empty() or _lobby:
		_steam.leaveLobby(lobby)  # the room closed while Steam was still making this
		return
	_lobby = lobby
	_steam.setLobbyData(lobby, "code", _code)
	_steam.setLobbyData(lobby, "host", str(my_id()))
	_steam.setLobbyData(lobby, "game", GAME)


## The Steam ID of the player hosting this code, or 0.
func find_host(code: String) -> int:
	_steam.addRequestLobbyListStringFilter("game", GAME, _steam.LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListStringFilter("code", code, _steam.LOBBY_COMPARISON_EQUAL)
	_steam.addRequestLobbyListDistanceFilter(_steam.LOBBY_DISTANCE_FILTER_WORLDWIDE)
	_steam.requestLobbyList()
	var lobbies: Array = await _steam.lobby_match_list
	for lobby: int in lobbies:
		if _steam.getLobbyData(lobby, "code") == code:
			return _steam.getLobbyData(lobby, "host").to_int()
	return 0
