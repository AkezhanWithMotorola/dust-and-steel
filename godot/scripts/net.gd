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
const NetSync := preload("res://scripts/netsync.gd")
## Sent in hello / welcome. A peer that sends no version is 1.12 or older: it has the 18 fighters and seven arenas
## of 1.12 and cannot take arena files.
const GAME_VER := "1.23.0"
const LEGACY_CHARS := 18
const LEGACY_MAPS := ["canyon", "snow", "bamboo", "port", "beach", "steppe", "grotto"]
const CONNECT_WAIT := 3.0
const MAX_DECOMPRESS := 1048576   # 1 MiB cap against malformed zstd decompression bombs
const KF_INTERVAL := 30           # full keyframe cadence (in snapshots) while delta-compressing
# ENetPacketPeer statistic ids (numeric so web builds without ENet still parse)
const _STAT_LOSS := 0
const _STAT_RTT := 3
const _STAT_RTT_VAR := 4
const _LOSS_SCALE := 65536.0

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
# adaptive UDP link quality (0 = full/good link, 1 = compact delta, 2 = low-bandwidth stable)
var net_tier := 0
var force_tier := -1       # tests: -1 auto, 0/1/2 force a compression tier
var link_rtt := 0          # ms (smoothed)
var link_loss := 0.0       # 0..1 (smoothed)
var link_var := 0          # RTT variance ms
var snaps_dropped := 0     # guest: sequence gaps observed

var _disco: PacketPeerUDP
var _disco_t := 0.0
var _try_ports: Array = []
var _try_t := 0           # msec when this port was tried (real time: frames can run faster)
var _peer_id := 0
var _stat_t := 0.0
var _bad_t := 0.0
var _good_t := 0.0
var _peer_loss := 0.0
var _snap_seq := 0
var _snap_frame := 0
var _kf_seq := -1
var _last_kf: Dictionary = {}
var _need_kf := false
var _snap_base: Dictionary = {}
var _snap_base_seq := -1
var _last_seq := -1
var _kf_req_ms := 0
var _guest_stat_t := 0.0
var _guest_rx_win := 0
var _guest_drop_win := 0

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
	_peer_id = 0
	_reset_adaptive()
	changed.emit()

func _reset_lobby() -> void:
	stage = "pick"
	picks = [-1, -1]
	votes = ["", ""]
	guest_loaded = false
	snap = null
	guest_in = null
	_reset_adaptive()

func _reset_adaptive() -> void:
	net_tier = 0
	link_rtt = 0
	link_loss = 0.0
	link_var = 0
	snaps_dropped = 0
	_stat_t = 0.0; _bad_t = 0.0; _good_t = 0.0; _peer_loss = 0.0
	_snap_seq = 0; _snap_frame = 0; _kf_seq = -1; _last_kf = {}; _need_kf = false
	_snap_base = {}; _snap_base_seq = -1; _last_seq = -1; _kf_req_ms = 0
	_guest_stat_t = 0.0; _guest_rx_win = 0; _guest_drop_win = 0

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
func _eff_tier() -> int:
	if peer_ver == "":
		return 0   # legacy peer: full snapshots only
	return clampi(force_tier, 0, 2) if force_tier >= 0 else net_tier

func send(m: Dictionary, reliable := true) -> void:
	if peer == null or not connected:
		return
	var b := var_to_bytes(m)
	var z_thresh := 200 if (not reliable and _eff_tier() > 0) else 1000
	if b.size() > z_thresh:
		# snapshots: packed small enough to fit one UDP datagram most of the time
		var packed := var_to_bytes({t="z", n=b.size(), z=b.compress(FileAccess.COMPRESSION_ZSTD)})
		if packed.size() < b.size():
			b = packed
	last_size = b.size()
	peer.set_target_peer(0)
	peer.transfer_channel = 0 if reliable else 1
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	peer.put_packet(b)

## Adaptive snapshot sender (host):
## - Tier 0 (good router/link): sends full snapshots at 60 Hz while maintaining the keyframe baseline in the background.
## - Tier 1 (mild lag/loss): switches immediately to compact delta snapshots (no cosmetic positions/trails) with periodic keyframes.
## - Tier 2 (heavy lag/loss): drops particles/popups, quantizes floats and throttles to 30/20 Hz so packets stay small and stable.
func send_snapshot(g, force_full := false) -> bool:
	if peer == null or not connected:
		return false
	_snap_frame += 1
	var tier := _eff_tier()
	if tier >= 2 and not force_full and not _need_kf and g.sfx_out.is_empty() and g.hap_out.is_empty():
		var stride := 3 if link_loss >= 0.12 else 2
		if (_snap_frame % stride) != 0:
			return false
	_snap_seq += 1
	var cur := NetSync.snapshot(g, tier)
	cur["seq"] = _snap_seq
	if tier == 0:
		# Good link: send full snapshot; keep baseline ready in background for instant fallback if lag starts.
		_last_kf = cur
		_kf_seq = _snap_seq
		_need_kf = false
		send(cur, false)
	elif force_full or _need_kf or _last_kf.is_empty() or (_snap_seq - _kf_seq) >= KF_INTERVAL:
		_last_kf = cur
		_kf_seq = _snap_seq
		_need_kf = false
		send(cur, false)
	else:
		send(NetSync.delta(cur, _last_kf, _snap_seq, _kf_seq), false)
	return true

func _poll_link(dt: float) -> void:
	if peer == null or not connected or peer_ver == "":
		return
	if is_client():
		_guest_stat_t += dt
		if _guest_stat_t >= 0.5:
			_guest_stat_t = 0.0
			if _guest_rx_win > 0 or _guest_drop_win > 0:
				send({t="nstat", d=_guest_drop_win, n=_guest_rx_win}, false)
				_guest_rx_win = 0
				_guest_drop_win = 0
		return
	if not is_host():
		return
	_stat_t += dt
	if _stat_t < 0.25:
		return
	var step := _stat_t
	_stat_t = 0.0
	var raw_loss := _peer_loss
	var raw_rtt := link_rtt
	var raw_var := link_var
	if _peer_id > 0 and peer.has_method("get_peer"):
		var ep = peer.get_peer(_peer_id)
		if ep != null:
			var eloss := float(ep.get_statistic(_STAT_LOSS)) / _LOSS_SCALE
			var ertt := int(ep.get_statistic(_STAT_RTT))
			var evar := int(ep.get_statistic(_STAT_RTT_VAR))
			raw_loss = maxf(raw_loss, eloss)
			# ENet initializes RTT to 500ms with 0 variance before the first real measurement.
			if not (ertt == 500 and evar == 0):
				raw_rtt = ertt
				raw_var = evar
	link_loss = lerpf(link_loss, clampf(raw_loss, 0.0, 1.0), 0.35)
	link_rtt = int(lerpf(float(link_rtt), float(raw_rtt), 0.35))
	link_var = int(lerpf(float(link_var), float(raw_var), 0.35))
	_peer_loss *= 0.5
	if force_tier >= 0:
		net_tier = clampi(force_tier, 0, 2)
		return
	if stage != "play" or not guest_loaded:
		_bad_t = 0.0
		_good_t = 0.0
		return
	var want := 0
	if link_loss >= 0.05 or link_rtt >= 180 or link_var >= 60:
		want = 2
	elif link_loss >= 0.015 or link_rtt >= 90 or link_var >= 30:
		want = 1
	if want > net_tier:
		_good_t = 0.0
		_bad_t += step
		if _bad_t >= 0.5:
			net_tier = want
			_bad_t = 0.0
	elif want < net_tier and link_loss < 0.005 and link_rtt < 70 and link_var < 20:
		_bad_t = 0.0
		_good_t += step
		if _good_t >= 3.0:
			net_tier = maxi(0, net_tier - 1)
			_good_t = 0.0
	else:
		_bad_t = 0.0
		_good_t = 0.0

func _req_kf() -> void:
	var now := Time.get_ticks_msec()
	if now - _kf_req_ms >= 250:
		_kf_req_ms = now
		send({t="kf"}, false)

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
	_poll_link(dt)
	while peer != null and peer.get_available_packet_count() > 0:
		var from = peer.get_packet_peer()
		var m = bytes_to_var(peer.get_packet())
		if m is Dictionary and m.get("t", "") == "z":
			var z = m.get("z", null)
			var n := int(m.get("n", 0))
			if z is PackedByteArray and n > 0 and n <= MAX_DECOMPRESS:
				var zb: PackedByteArray = z
				var raw: PackedByteArray = zb.decompress(n, FileAccess.COMPRESSION_ZSTD)
				m = bytes_to_var(raw) if raw.size() == n else null
			else:
				m = null
		if m is Dictionary:
			_on_msg(m, from)

func _on_msg(m: Dictionary, from: int) -> void:
	var o := 1 - me()
	match m.get("t", ""):
		"hello":
			if is_host() and str(m.get("v", "")) == MAGIC:
				_peer_id = from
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
			_peer_id = from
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
			var mid := str(m.get("id", ""))
			if mid != "":
				if not mid in peer_maps: peer_maps.append(mid)
				sync_note = Lang.t("net_map_sent", {m=Lang.t("map_" + mid)})
				changed.emit()
		"bye":
			_lost()
		"pick":
			var pid := int(m.get("id", -1))
			picks[o] = pid if pid >= -1 and pid < my_chars() else -1   # a fighter this device cannot draw does not count
			_lobby_step()
		"vote":
			var mv := str(m.get("m", ""))
			votes[o] = mv if mv.is_valid_int() or mv in my_maps() else ""
			_lobby_step()
		"mode":
			var md := str(m.get("m", ""))
			if stage != "play" and md in ["duel", "coop"]:
				mode = md
				votes = ["", ""]
				changed.emit()
		"nick":
			nicks[o] = str(m.get("n", "")).strip_edges().left(16)
			changed.emit()
		"snap":
			var seq := int(m.get("seq", -1))
			if seq >= 0:
				if _last_seq >= 0 and seq > _last_seq + 1:
					var gap := seq - _last_seq - 1
					snaps_dropped += gap
					_guest_drop_win += gap
				_last_seq = seq
				_snap_base = m
				_snap_base_seq = seq
			_guest_rx_win += 1
			snap = m
			snaps_in += 1
		"dsnap":
			var seq := int(m.get("seq", -1))
			var base := int(m.get("base", -2))
			if _last_seq >= 0 and seq > _last_seq + 1:
				var gap := seq - _last_seq - 1
				snaps_dropped += gap
				_guest_drop_win += gap
			if base == _snap_base_seq and not _snap_base.is_empty():
				if seq >= 0: _last_seq = seq
				_guest_rx_win += 1
				snap = NetSync.merge_delta(_snap_base, m)
				snaps_in += 1
			else:
				snaps_dropped += 1
				_guest_drop_win += 1
				_req_kf()
		"kf":
			if is_host():
				_need_kf = true
		"nstat":
			if is_host():
				var d := maxi(0, int(m.get("d", 0)))
				var n := maxi(0, int(m.get("n", 0)))
				if d + n > 0:
					_peer_loss = maxf(_peer_loss, float(d) / float(d + n))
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
