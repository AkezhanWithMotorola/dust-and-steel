extends Node
## Two-player LAN multiplayer (autoload `Net`).
##
## Player 1 creates a room: the game opens UDP port 83 (ENet) and becomes the host. The host runs the whole
## match: it sends the arena as XML, then every frame a snapshot with player 1's movement (X/Y) and pressed
## buttons, the buttons player 2 may use right now, the movements of the bots (gulls, fish, chicks…) and the rest
## of the fight state. Player 2 joins the room and sends its own movement (X/Y) and pressed buttons to port 83.
##
## Ports below 1024 need admin rights on Linux, Android and macOS. When port 83 cannot be opened the room falls
## back to PORT_FALLBACK, and the guest tries both. Rooms announce themselves by UDP broadcast on DISCO_PORT.

signal changed          # lobby state, connection state or room list changed
signal message(m)       # a game message from the other player: start, over

const PORT := 83
const PORT_FALLBACK := 8383
const DISCO_PORT := 8384
const MAGIC := "DUSTSTEEL1"
const D := preload("res://scripts/data.gd")
const Maps := preload("res://scripts/maps.gd")
## Sent in hello / welcome. A peer that sends no version is 1.12 or older: it has the 18 fighters and seven arenas
## of 1.12 and cannot take arena files.
const GAME_VER := "1.18.0"
const LEGACY_CHARS := 18
const LEGACY_MAPS := ["canyon", "snow", "bamboo", "port", "beach", "steppe", "grotto"]
const CONNECT_WAIT := 3.0

var role := ""             # "", "host", "client"
var port := 0
var connected := false
var peer                   # ENetMultiplayerPeer (not typed: the web build has no ENet)
var err := ""              # "", "port", "connect", "lost"
var target_ip := ""
var rooms := {}            # ip -> {port, t}
# lobby
var stage := "pick"        # pick, vote, play
var mode := "duel"         # duel: 1 vs 1 on a voted arena; coop: both players against a voted boss
var picks := [-1, -1]      # fighter id chosen by player 1 / player 2
var votes := ["", ""]      # arena (duel) or boss id (co-op) voted by player 1 / player 2
var nicks := ["", ""]      # player 1 / player 2 nicknames (profile)
var result := ""           # last match result line, shown in the lobby
# version handshake: what the other device has
var peer_ver := ""         # "" = an old version without the handshake
var peer_maps: Array = []  # arenas the other device can show
var peer_chars := 0        # fighters the other device knows (ids below this)
var sync_note := ""        # lobby line: arena files sent / received, or what the other device lacks
var bot_note := ""         # lobby line: the bot model upload / download
var maps_got: Array = []   # guest: arena files received from the host this session
var fake_old := false      # tests: pretend to be a device without the Oasis arena and without the newest fighter
# in-match traffic (latest only: old snapshots and inputs are worthless)
var snap = null            # host -> guest
var guest_in = null        # guest -> host
var guest_loaded := false
var last_size := 0         # bytes of the last packet sent (tests)
var snaps_in := 0          # snapshots received (tests)

var _disco: PacketPeerUDP
var _disco_t := 0.0
var _try_ports: Array = []
var _try_t := 0           # msec when this port was tried (real time: frames can run faster)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

## LAN play needs ENet and UDP sockets: not in the browser build.
static func supported() -> bool:
	return ClassDB.class_exists("ENetMultiplayerPeer") and not OS.has_feature("web")

func active() -> bool:
	return role != "" and connected

func is_host() -> bool:
	return role == "host"

func is_client() -> bool:
	return role == "client"

## My player index: 0 for the host (player 1), 1 for the guest (player 2).
func me() -> int:
	return 1 if role == "client" else 0

# ---------------------------------------------------------------- room
## Opens port 83 (or the fallback) and waits for player 2. Returns false when no port could be opened.
func host() -> bool:
	leave()
	err = ""
	if not supported():
		err = "port"
		changed.emit()
		return false
	for p in [PORT, PORT_FALLBACK]:
		var e = ClassDB.instantiate("ENetMultiplayerPeer")
		if e.create_server(p, 1, 2) == OK:
			peer = e
			port = p
			break
	if peer == null:
		err = "port"
		changed.emit()
		return false
	peer.peer_disconnected.connect(_on_peer_gone)
	role = "host"
	mode = "duel"
	_reset_lobby()
	_disco = PacketPeerUDP.new()
	_disco.set_broadcast_enabled(true)
	_disco.set_dest_address("255.255.255.255", DISCO_PORT)
	_disco_t = 0.0
	changed.emit()
	return true

## Starts listening for rooms in the local network.
func browse() -> void:
	leave()
	rooms = {}
	_disco = PacketPeerUDP.new()
	_disco.bind(DISCO_PORT)
	changed.emit()

## Connects to a room. port 0 tries port 83 first, then the fallback.
func join(ip: String, p := 0) -> void:
	var keep_rooms = rooms
	leave()
	rooms = keep_rooms
	err = ""
	role = "client"
	target_ip = ip.strip_edges()
	_try_ports = [p] if p > 0 else [PORT, PORT_FALLBACK]
	if not supported(): _try_ports = []
	_reset_lobby()
	_next_port()
	changed.emit()

func _next_port() -> void:
	if peer != null:
		peer.close()
		peer = null
	if _try_ports.is_empty():
		err = "connect"
		role = ""
		changed.emit()
		return
	port = _try_ports.pop_front()
	peer = ClassDB.instantiate("ENetMultiplayerPeer")
	if peer.create_client(target_ip, port, 2) != OK:
		peer = null
		_next_port()
		return
	_try_t = Time.get_ticks_msec()

## Closes the room or the connection and tells the other player.
func leave() -> void:
	var p = peer
	if p != null:
		var notify_peer: bool = connected and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
		if notify_peer: send({t="bye"})
		peer = null
		connected = false
		if notify_peer: p.poll()
		p.close()
	peer = null
	if _disco != null:
		_disco.close()
	_disco = null
	role = ""
	connected = false
	port = 0
	snap = null
	guest_in = null
	guest_loaded = false
	nicks = ["", ""]
	peer_ver = ""; peer_maps = []; peer_chars = 0; sync_note = ""; bot_note = ""
	changed.emit()

func _reset_lobby() -> void:
	stage = "pick"
	picks = [-1, -1]
	votes = ["", ""]
	guest_loaded = false
	snap = null
	guest_in = null

## Duel or co-op. Either player may switch; the arena / boss votes start over.
func set_mode(m: String) -> void:
	if m == mode or stage == "play":
		return
	mode = m
	votes = ["", ""]
	send({t="mode", m=m})
	changed.emit()

## My nickname (from the profile), shown to the other player and over my HUD bar.
func my_nick() -> String:
	return str(Save.get_value("nick", "")).strip_edges().left(16)

func _send_nick() -> void:
	nicks[me()] = my_nick()
	send({t="nick", n=nicks[me()]})

## Back to the fighter choice after a match (both sides call it).
func new_lobby(res: String) -> void:
	result = res
	_reset_lobby()
	changed.emit()

## The LAN (IPv4) addresses of this device, for player 2 to type in.
static func local_ips() -> Array:
	var out = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out

# ---------------------------------------------------------------- lobby
func pick(id: int) -> void:
	if not can_pick(id):
		return
	picks[me()] = id
	send({t="pick", id=id})
	_lobby_step()

func vote(m: String) -> void:
	if not can_vote(m):
		return
	votes[me()] = m
	send({t="vote", m=m})
	_lobby_step()

## The host decides when both have chosen: fighters first, then the arena.
## Same vote: that arena. Different votes: one of the two, at random.
func _lobby_step() -> void:
	if stage == "pick" and picks[0] >= 0 and picks[1] >= 0:
		stage = "vote"
	for i in 2:
		# a vote cast just before the mode switched does not count
		if votes[i] != "" and votes[i].is_valid_int() != (mode == "coop"): votes[i] = ""
	if is_host() and stage == "vote" and votes[0] != "" and votes[1] != "":
		stage = "play"
		var m: String = votes[0] if votes[0] == votes[1] else votes[randi() % 2]
		if mode == "coop":
			message.emit({t="host_start", map="", boss=int(m)})
		else:
			message.emit({t="host_start", map=m})
	changed.emit()

# ---------------------------------------------------------------- traffic
func send(m: Dictionary, reliable := true) -> void:
	if peer == null or not connected:
		return
	var b := var_to_bytes(m)
	if b.size() > 1000:
		# snapshots: packed small enough to fit one UDP datagram most of the time
		b = var_to_bytes({t="z", n=b.size(), z=b.compress(FileAccess.COMPRESSION_ZSTD)})
	last_size = b.size()
	peer.set_target_peer(0)
	peer.transfer_channel = 0 if reliable else 1
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	peer.put_packet(b)

func _process(dt: float) -> void:
	_discovery(dt)
	if peer == null:
		return
	peer.poll()
	if peer == null:
		return
	var st = peer.get_connection_status()
	if is_client() and not connected:
		if st == MultiplayerPeer.CONNECTION_CONNECTED:
			connected = true
			send(_hello("hello"))
			_send_nick()
			changed.emit()
		elif st == MultiplayerPeer.CONNECTION_DISCONNECTED or Time.get_ticks_msec() - _try_t > CONNECT_WAIT * 1000:
			_next_port()
		return
	if is_client() and connected and st == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_lost()
		return
	while peer != null and peer.get_available_packet_count() > 0:
		var from = peer.get_packet_peer()
		var m = bytes_to_var(peer.get_packet())
		if m is Dictionary and m.get("t", "") == "z":
			m = bytes_to_var(m.z.decompress(int(m.n), FileAccess.COMPRESSION_ZSTD))
		if m is Dictionary:
			_on_msg(m, from)

func _on_msg(m: Dictionary, _from: int) -> void:
	var o := 1 - me()
	match m.get("t", ""):
		"hello":
			if is_host():
				connected = true
				_reset_lobby()
				_peer_info(m)
				send(_hello("welcome"))
				send({t="mode", m=mode})
				_send_nick()
				_send_maps()
				message.emit({t="peer_ready"})
				changed.emit()
		"welcome":
			_peer_info(m)
			message.emit({t="peer_ready"})
			changed.emit()
		"map_file":
			# guest: an arena the host has and this device does not: checked, saved, playable at once
			var id := Maps.receive(str(m.get("xml", "")))
			if id != "":
				maps_got.append(id)
				sync_note = Lang.t("net_map_got", {m=Lang.t("map_" + id)})
				send({t="map_ok", id=id})
			else:
				sync_note = Lang.t("net_map_bad")
			changed.emit()
		"map_ok":
			if not str(m.id) in peer_maps: peer_maps.append(str(m.id))
			sync_note = Lang.t("net_map_sent", {m=Lang.t("map_" + str(m.id))})
			changed.emit()
		"bye":
			_lost()
		"pick":
			var pid := int(m.id)
			picks[o] = pid if pid >= -1 and pid < my_chars() else -1   # a fighter this device cannot draw does not count
			_lobby_step()
		"vote":
			var mv := str(m.m)
			votes[o] = mv if mv.is_valid_int() or mv in my_maps() else ""
			_lobby_step()
		"mode":
			if stage != "play" and str(m.m) in ["duel", "coop"]:
				mode = str(m.m)
				votes = ["", ""]
				changed.emit()
		"nick":
			nicks[o] = str(m.n).strip_edges().left(16)
			changed.emit()
		"snap":
			snap = m
			snaps_in += 1
		"in":
			guest_in = m
		"loaded":
			guest_loaded = true
		_:
			message.emit(m)

func my_chars() -> int:
	return D.CHARS.size() - (1 if fake_old else 0)

func my_maps() -> Array:
	var out := Maps.ids()
	if fake_old and not "oasis" in maps_got: out.erase("oasis")
	return out

func _hello(t: String) -> Dictionary:
	return {t=t, v=MAGIC, ver=GAME_VER, maps=my_maps(), chars=my_chars()}

func _peer_info(m: Dictionary) -> void:
	peer_ver = str(m.get("ver", ""))
	peer_maps = []
	for x in m.get("maps", LEGACY_MAPS):
		if x is String and x.length() < 24: peer_maps.append(x)
	peer_chars = clampi(int(m.get("chars", LEGACY_CHARS)), 0, 999)
	sync_note = ""
	var lacks := []
	for id in range(peer_chars, my_chars()):
		lacks.append(Lang.t("n_" + D.CHARS[id].key))
	if peer_ver == "":
		sync_note = Lang.t("net_old_peer")
	elif not lacks.is_empty():
		sync_note = Lang.t("net_no_fighters", {f=", ".join(lacks)})

## Host: every XML arena the guest lacks goes over as a file before anyone votes.
func _send_maps() -> void:
	if peer_ver == "":
		return   # an old version cannot read arena files
	for id in my_maps():
		if Maps.is_xml(id) and not id in peer_maps:
			send({t="map_file", id=id, xml=Maps.xml_of(id)})

## Fighters and arenas both devices can show (fighters and built-in arenas are program code).
func can_pick(id: int) -> bool:
	return not connected or (id < peer_chars and id < my_chars())

func can_vote(m: String) -> bool:
	if m.is_valid_int():
		return true
	return not connected or (m in peer_maps and m in my_maps())

func _on_peer_gone(_id: int) -> void:
	if connected:
		_lost()

func _lost() -> void:
	var was = role
	connected = false # Already gone. Avoid a reply or a second poll inside peer_disconnected.
	leave()
	err = "lost" if was != "" else err
	message.emit({t="lost"})
	changed.emit()

## Host: announce the room once a second. Guest browsing: collect announcements.
func _discovery(dt: float) -> void:
	if _disco == null:
		return
	if is_host():
		if connected:
			return
		_disco_t -= dt
		if _disco_t <= 0:
			_disco_t = 1.0
			_disco.put_packet(("%s|%d" % [MAGIC, port]).to_utf8_buffer())
		return
	var fresh := false
	while _disco.get_available_packet_count() > 0:
		var txt := _disco.get_packet().get_string_from_utf8()
		var ip := _disco.get_packet_ip()
		var parts := txt.split("|")
		if parts.size() == 2 and parts[0] == MAGIC:
			fresh = fresh or not rooms.has(ip)
			rooms[ip] = {port=int(parts[1]), t=Time.get_ticks_msec()}
	for ip in rooms.keys():
		if Time.get_ticks_msec() - rooms[ip].t > 4000:
			rooms.erase(ip)
			fresh = true
	if fresh:
		changed.emit()
