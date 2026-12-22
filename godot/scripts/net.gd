extends Node
## Two-player LAN multiplayer (autoload `Net`).
##
## Player 1 creates a room: the game opens UDP port 83 (ENet) and becomes the host. The host runs the whole
## match: it sends the arena as XML, then every frame a snapshot with player 1's movement (X/Y) and pressed
## buttons, the buttons player 2 may use right now, the movements of the bots (gulls, fish, chicks…) and the rest
## of the fight state. Player 2 joins the room and sends its own movement (X/Y) and pressed buttons to port 83.
##
## Snapshot link (netcodec.gd): "adaptive" sends deltas against the last snapshot player 2 confirmed, compressed
## only when that helps, and adapts to the link; "original" sends every whole snapshot uncompressed. Player 2
## chooses (its phone rebuilds the picture), either player may switch it in the lobby.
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
const GAME_VER := "1.26.0"
const LEGACY_CHARS := 18
const LEGACY_MAPS := ["canyon", "snow", "bamboo", "port", "beach", "steppe", "grotto"]
const CONNECT_WAIT := 3.0
const Codec := preload("res://scripts/netcodec.gd")
const NetPlay := preload("res://scripts/netplay.gd")
const LINK_MODES := ["adaptive", "original"]
const MTU := 1392          # ENet's datagram size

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
var link_mode := "adaptive"  # adaptive / original (see netcodec.gd)
const HZ := [60, 30, 20]     # snapshots a second: a fast link and a fast host, the usual, a poor link
var hz := 1                  # index into HZ
var cost := 0.0              # host: ms spent on one snapshot (smoothed)
var used_in := -1            # host: player 2's last input the fight has used
var play = NetPlay.new()     # guest: smooth playback of the snapshots and my own fighter's prediction
var _next_snap := 0.0
var _last_snap := 0.0
var _hz_t := 0.0
var _look = null             # host: what player 2 must learn at once (a strike, a hit, a new phase)
var enc = Codec.Enc.new()    # host: snapshot encoder
var dec = Codec.Dec.new()    # guest: snapshot decoder
var host_ai := {}          # the AI of this match: always the host's ({lvl, fights}); shown in the lobby
# multiplayer loading, step by step: assets, player data, the map from the host, then the host's answer
var mp_load := {}
var _guest_peer := 0

var _disco: PacketPeerUDP
var _disco_t := 0.0
var _try_ports: Array = []
var _try_t := 0           # msec when this port was tried (real time: frames can run faster)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var lm := str(Save.get_value("net_link", "adaptive"))
	link_mode = lm if lm in LINK_MODES else "adaptive"

## Adaptive or original snapshots. Saved on this device and sent to the other one.
func set_link(m: String, tell := true) -> void:
	if not m in LINK_MODES:
		return
	link_mode = m
	enc.mode = m
	if tell:
		Save.set_value("net_link", m)   # my own choice; the other player's is used for the match, not saved
		send({t="link", m=m})
	changed.emit()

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
	enc.reset(); dec.reset(); play.reset()
	host_ai = {}
	mp_load = {}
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
	enc.mode = link_mode
	mp_load = {}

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

## A new match: the snapshot numbers and the delta history start over (the last match's figures stay
## readable in the lobby until then).
func new_match() -> void:
	enc.reset()
	dec.reset()
	play.reset()
	enc.mode = link_mode
	snap = null
	hz = 1; cost = 0.0; used_in = -1; _next_snap = 0.0; _last_snap = 0.0; _hz_t = 0.0; _look = null
	_no_throttle()

## ENet drops unreliable packets by itself when the round trip wobbles, as it always does on Wi-Fi: a second of
## jitter could cost half of the snapshots and inputs. They are small and few, so that is switched off.
func _no_throttle() -> void:
	if peer == null or not connected or not peer.has_method("get_peer"): return
	var pp = peer.get_peer(_guest_peer if is_host() else 1)
	if pp != null: pp.throttle_configure(5000, 32, 0)

## Sends what is queued now. Without it a packet waits for the next frame's poll: 16 ms more each way.
func flush() -> void:
	if peer != null and connected and peer.host != null: peer.host.flush()

## The other device runs at least this version.
func peer_from(v: String) -> bool:
	return peer_ver != "" and not Updater.newer(v, peer_ver)

## Host: is it time for a snapshot? They leave by the clock, not once per drawn frame (a 120 Hz phone would send
## and pack twice as many as anyone can see), but a strike, a hit or a new phase does not wait for its turn.
func snap_due(g) -> bool:
	if not peer_from("1.26.0") or link_mode == "original":
		return true
	var now := Time.get_ticks_usec() / 1000.0
	var look := [g.ph, g.cut != null, g.grab != null, g.fin != null, g.clash != null, g.proj.size(), g.loading == null]
	for f in g.F: look.append_array([f.st, f.atk, f.combo, int(f.hp), f.i])
	var urgent: bool = _look != null and look != _look and now - _last_snap >= 14.0
	if not urgent and now + 4.0 < _next_snap:
		return false
	_look = look
	var every: float = 1000.0 / HZ[hz]
	_next_snap = maxf(_next_snap + every, now + every * .5) if not urgent else now + every
	_last_snap = now
	return true

## The rate follows the network and this phone: every change needs a steady second or two behind it.
func _pace(dt: float) -> void:
	var want := 1
	if enc.loss > .10 or enc.rtt > 180.0: want = 2
	elif enc.loss < .02 and enc.rtt < 60.0 and cost < 2.0 and Engine.get_frames_per_second() >= 55: want = 0
	if want == hz: _hz_t = 0.0; return
	_hz_t += dt
	if _hz_t > (1.0 if want > hz else 2.5):
		hz += 1 if want > hz else -1
		_hz_t = 0.0

## Host: one frame's snapshot through the codec. Returns false when the adaptive link skips this frame
## (half rate on a slow link): the caller keeps the frame's sounds for the next packet.
func send_snap(s: Dictionary) -> bool:
	if peer == null or not connected:
		return true
	if not peer_has_steps():
		send(s, false)   # player 2 runs 1.24 or older: whole snapshots, as that version expects
		return true
	enc.mode = link_mode
	_measure_link()
	var events := {sfx=s.get("sfx", []), hap=s.get("hap", [])}
	var body := s.duplicate()
	body.erase("sfx"); body.erase("hap")
	var meta := {}
	if peer_from("1.26.0"):
		events["parts"] = s.get("sp", []); events["pops"] = s.get("pp", [])
		body.erase("sp"); body.erase("pp")
		meta = {ts=Time.get_ticks_usec() / 1000.0, iq=used_in}
		enc.half = false   # the pace is set by snap_due
	var b: PackedByteArray = enc.encode(body, events, meta)
	if b.is_empty():
		return false
	last_size = b.size()
	# a keyframe that does not fit one UDP datagram goes reliably (its pieces are resent, never lost);
	# deltas and small keyframes go unreliably: a late picture is worthless
	var big_key: bool = enc.last_kind.begins_with("key") and b.size() > MTU
	peer.set_target_peer(0)
	peer.transfer_channel = 0 if big_key else 1
	peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if big_key else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	peer.put_packet(b)
	flush()
	return true

## Round trip and packet loss of the link to player 2, as ENet measures them.
func _measure_link() -> void:
	if _guest_peer == 0 or not peer.has_method("get_peer"):
		return
	var pp = peer.get_peer(_guest_peer)
	if pp == null:
		return
	# ENetPacketPeer.PEER_ROUND_TRIP_TIME = 3, PEER_PACKET_LOSS = 0, PACKET_LOSS_SCALE = 65536
	# (numbers: the web build has no ENet classes to name)
	var rtt := float(pp.get_statistic(3))
	var lost := float(pp.get_statistic(0)) / 65536.0
	enc.link(rtt, clampf(lost, 0.0, 1.0))
	_pace(1.0 / HZ[hz])

## The lobby / HUD line: mode, bandwidth, how much smaller than whole snapshots, round trip.
func link_line() -> String:
	if is_host():
		return Lang.t("net_link_stat_" + link_mode, {kb="%.1f" % (enc.rate() / 1024.0), x="%.1f" % enc.ratio(),
			ms=int(enc.rtt), half=" · %d/s" % HZ[hz] if link_mode == "adaptive" and peer_from("1.26.0") else (Lang.t("net_link_half") if enc.half else "")})
	return Lang.t("net_link_stat_" + (dec.mode if dec.mode != "" else link_mode), {kb="%.1f" % (dec.rate() / 1024.0),
		x="%.1f" % dec.ratio(), ms=int(play.delay), half=""})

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
			send({t="link", m=link_mode})   # player 2's phone decides how the picture arrives
			changed.emit()
		elif st == MultiplayerPeer.CONNECTION_DISCONNECTED or Time.get_ticks_msec() - _try_t > CONNECT_WAIT * 1000:
			_next_port()
		return
	if is_client() and connected and st == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_lost()
		return
	# Leave time for rendering and controls even during a burst of lobby messages.
	var remaining := 64
	while peer != null and remaining > 0 and peer.get_available_packet_count() > 0:
		remaining -= 1
		var from = peer.get_packet_peer()
		if is_host(): _guest_peer = from
		var raw: PackedByteArray = peer.get_packet()
		var m = Codec.Packet.unpack(raw, raw.size(), 0, Codec.MAX_PACKET)
		if not m is Dictionary or not m.get("t") is String: continue
		if m.t == "z":
			m = Codec.Packet.unpack(m.get("z"), m.get("n"), 1, Codec.MAX_PACKET)
		if not m is Dictionary or not m.get("t") is String: continue
		if m.t == "snap":
			# the host's picture: rebuilt by the decoder (deltas, zstd) on the fly
			if is_client():
				var full = dec.decode(m, raw.size())
				if full != null:
					play.push(full, dec.last, dec.ts, dec.iq)
					snap = full
					snaps_in += 1
			continue
		_on_msg(m, from)

func _on_msg(m: Dictionary, _from: int) -> void:
	var o := 1 - me()
	var kind = m.get("t")
	if not kind is String: return
	if kind in ["hello", "loaded", "in", "map_ok", "bot_up", "ld"] and not is_host(): return
	if kind in ["welcome", "map_file", "start", "pdata", "over", "bot_ack", "bot_model", "ai"] and not is_client(): return
	if kind in ["hello", "welcome"]:
		if not m.get("chars", LEGACY_CHARS) is int or not m.get("maps", LEGACY_MAPS) is Array: return
		if not m.get("ver", "") is String or m.get("ver", "").length() > 40: return
	if kind in ["mode", "vote", "link"] and not m.get("m") is String: return
	match kind:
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
			if not m.get("xml") is String or maps_got.size() >= Maps.USER_LIMIT: return
			var id := Maps.receive(m.xml)
			if id != "":
				maps_got.append(id)
				sync_note = Lang.t("net_map_got", {m=Lang.t("map_" + id)})
				send({t="map_ok", id=id})
			else:
				sync_note = Lang.t("net_map_bad")
			changed.emit()
		"map_ok":
			if not m.get("id") is String or not m.id in my_maps(): return
			if not str(m.id) in peer_maps: peer_maps.append(str(m.id))
			sync_note = Lang.t("net_map_sent", {m=Lang.t("map_" + str(m.id))})
			changed.emit()
		"bye":
			_lost()
		"pick":
			if stage == "play" or not m.get("id") is int: return
			var pid := int(m.id)
			picks[o] = pid if pid >= -1 and pid < my_chars() else -1   # a fighter this device cannot draw does not count
			_lobby_step()
		"vote":
			if stage == "play": return
			var mv := str(m.m)
			votes[o] = mv if can_vote(mv) else ""
			_lobby_step()
		"mode":
			if stage != "play" and str(m.m) in ["duel", "coop"]:
				mode = str(m.m)
				votes = ["", ""]
				changed.emit()
		"nick":
			if not m.get("n") is String: return
			nicks[o] = m.n.strip_escapes().strip_edges().left(16)
			changed.emit()
		"in":
			if not m.get("ack", -1) is int or not m.get("h") is Dictionary or not m.get("c") is Dictionary: return
			guest_in = m
			var a := int(m.get("ack", -1))
			if a <= enc.seq: enc.ack = maxi(enc.ack, a)   # an ack from before this match is ignored
		"link":
			if str(m.m) in LINK_MODES: set_link(str(m.m), false)
		"ai":
			if not m.get("fights", 0) is int or not m.get("lvl", "") is String: return
			host_ai = {lvl=str(m.get("lvl", "")), fights=int(m.get("fights", 0))}
			changed.emit()
		"ld":
			# multiplayer loading steps reported by the other side
			for k in ["map", "pdata"]:
				if m.get(k) is bool: mp_load[k] = m[k]
		"loaded":
			guest_loaded = true
		"bot_up", "bot_model":
			if m.get("m") is Dictionary: message.emit(m)
		"bot_ack":
			if m.get("ok") is bool and m.get("cells", 0) is int and m.get("ctx", 0) is int: message.emit(m)
		"start":
			if m.get("xml") is String and m.xml.length() <= Maps.MAX_BYTES: message.emit(m)
		"pdata":
			if m.get("ai", {}) is Dictionary and m.get("ai", {}).get("fights", 0) is int: message.emit(m)
		"over":
			if m.get("wins") is Array and m.wins.size() == 2 and m.wins.all(func(v): return v is int and v >= 0 and v <= 2):
				message.emit(m)

## The other device knows the multiplayer loading steps and the snapshot codec (1.25 and newer).
func peer_has_steps() -> bool:
	return peer_ver != "" and not Updater.newer("1.25.0", peer_ver)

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
	for x in m.get("maps", LEGACY_MAPS).slice(0, 128):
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
		return m.length() <= 4 and int(m) in D.BOSS_IDS
	return m in my_maps() and (not connected or m in peer_maps)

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
