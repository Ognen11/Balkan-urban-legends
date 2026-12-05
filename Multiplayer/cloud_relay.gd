extends Node

const Relay := preload("res://Multiplayer/party_relay.gd")


func _ready() -> void:
	var address := "0.0.0.0"
	var port := Relay.PORT
	var cert_path := ""
	var key_path := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--cert="):
			cert_path = argument.trim_prefix("--cert=")
		elif argument.begins_with("--key="):
			key_path = argument.trim_prefix("--key=")
		elif argument.begins_with("--bind="):
			address = argument.trim_prefix("--bind=")
		elif argument.begins_with("--relay-port="):
			port = argument.trim_prefix("--relay-port=").to_int()

	var certificate := X509Certificate.new()
	var key := CryptoKey.new()
	if cert_path.is_empty() or key_path.is_empty() or certificate.load(cert_path) != OK or key.load(key_path) != OK:
		push_error("Supply a valid relay certificate and private key using --cert and --key.")
		get_tree().quit(1)
		return

	var relay := Relay.new()
	var result := relay.listen(address, port)
	if result == OK:
		result = relay.peer.host.dtls_server_setup(TLSOptions.server(key, certificate))
	if result != OK:
		relay.free()
		push_error("Could not start the public relay on %s:%d (%s)." % [address, port, error_string(result)])
		get_tree().quit(1)
		return
	add_child(relay)
	print("Party relay listening on %s:%d" % [address, relay.peer.host.get_local_port()])
