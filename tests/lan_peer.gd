extends SceneTree
# Usage: --script res://tests/lan_peer.gd -- host|player|spec
var role := ""
var t := 0.0
var got: Array = []
var net
var started := false


func _initialize() -> void:
	role = OS.get_cmdline_user_args()[0]
	net = root.get_node("Net")
	net.message.connect(func(d): got.append(d); _on_msg(d))
	net.connected.connect(func():
		if role == "player":
			net.send({"t": "hello"})
		elif role == "spec":
			net.send({"t": "watch"}))


func _on_msg(d: Dictionary) -> void:
	var from := int(d.get("_from", 0))
	if role == "host":
		if d["t"] == "watch":
			net.add_spectator(from)
			net.send_to(from, {"t": "spec_sync"})
		elif d["t"] == "hello":
			net.send({"t": "start"})
			net.send_spec({"t": "spec_move"})
	else:
		print(role, " got ", d["t"])


func _process(delta: float) -> bool:
	t += delta
	if not started and t > 0.3:
		started = true
		if role == "host":
			print("host err ", net.host_lan())
		else:
			print("join err ", net.join_lan("127.0.0.1"))
	if t > 8.0:
		print(role, " msgs: ", got.map(func(x): return x["t"]))
		quit(0)
	return false
