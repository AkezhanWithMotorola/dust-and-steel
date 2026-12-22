extends RefCounted
## How the host's snapshots travel to player 2 (see net.gd). Two link modes:
##
## - "original": every frame the whole snapshot as it is, uncompressed. Simple and robust, but large
##   (several KB a frame, split by ENet into several UDP datagrams).
## - "adaptive": the host sends only what changed since the last snapshot player 2 confirmed (a delta),
##   and compresses each packet with zstd only when that makes it smaller. It watches the link (round trip,
##   lost packets, bandwidth) and adapts: more full keyframes when packets get lost, half the snapshot rate
##   when the link is slow. Player 2's phone decompresses and rebuilds the full snapshot on the fly.
##
## Host side: Enc. Guest side: Dec. Both keep a short history of full snapshots, keyed by sequence number.

const MAX_PACKET := 1024 * 1024
const MAX_FRAME := 512 * 1024

class Packet:
	static func unpack(payload, length, compressed, limit: int):
		if not payload is PackedByteArray or payload.size() < 4 or payload.size() > limit: return null
		if not length is int or length < 4 or length > limit: return null
		if not compressed is int or not compressed in [0, 1]: return null
		var raw: PackedByteArray = payload.decompress(length, ZSTD) if compressed == 1 else payload
		if raw.size() != length: return null
		return bytes_to_var(raw)

const ZSTD := FileAccess.COMPRESSION_ZSTD
const HIST := 40          # host: full snapshots kept as delta bases (frames)
const KEEP := 64          # guest: rebuilt snapshots kept, so any base the host may use is here
const MAX_AGE := 30       # a base older than this many snapshots: send a keyframe instead
const KEY_EVERY := 120    # a keyframe at least every 2 s (60 Hz)
const KEY_EVERY_LOSSY := 30
const REPEAT := 8         # events of this many unconfirmed snapshots travel again with the next one
const ZMIN := 160         # packets below this are sent raw: compression would not pay off
const ZGAIN := .85        # compressed packet used only when at most 85 % of the raw one

# ---------------------------------------------------------------- delta
static func diff(a, b, depth: int):
	return Delta.diff(a, b, depth)

static func patch(a, d):
	return Delta.patch(a, d)

class Delta:
	## What changed from a to b, `depth` levels deep. Dictionaries: {"@d": {key: change}, "@x": [removed keys]};
	## arrays of the same length: {"@a": {index: change}}; anything else: the new value. null = no change.
	static func diff(a, b, depth: int):
		if typeof(a) == typeof(b) and a == b:
			return null
		if depth > 0 and a is Dictionary and b is Dictionary and not b.has("@f"):
			var ch := {}
			for k in b:
				if not a.has(k):
					ch[k] = b[k]
				else:
					var d = diff(a[k], b[k], depth - 1)
					if d != null: ch[k] = d
			var gone := []
			for k in a:
				if not b.has(k): gone.append(k)
			var out := {"@d": ch}
			if not gone.is_empty(): out["@x"] = gone
			return out
		if depth > 0 and a is Array and b is Array and a.size() == b.size():
			var ch := {}
			for i in b.size():
				var d = diff(a[i], b[i], depth - 1)
				if d != null: ch[i] = d
			return {"@a": ch}
		if b == null:
			return {"@n": true}   # a value that became null (null itself means "unchanged")
		return b

	## Check the complete patch against the saved base before making any changes.
	static func valid(a, d, depth := 3) -> bool:
		if not d is Dictionary: return true
		if d.has("@a"):
			if depth <= 0 or not a is Array or not d["@a"] is Dictionary: return false
			for i in d["@a"]:
				if not i is int or i < 0 or i >= a.size(): return false
				if not valid(a[i], d["@a"][i], depth - 1): return false
		elif d.has("@d"):
			if depth <= 0 or not a is Dictionary or not d["@d"] is Dictionary or not d.get("@x", []) is Array: return false
			for k in d["@d"]:
				if not valid(a.get(k), d["@d"][k], depth - 1): return false
		return true

	## Rebuilds b from a and diff(a, b). Never changes a: changed containers are copied.
	static func patch(a, d):
		if d is Dictionary:
			if d.has("@d") and a is Dictionary:
				var o: Dictionary = a.duplicate()
				var ch: Dictionary = d["@d"]
				for k in ch:
					o[k] = patch(a.get(k), ch[k])
				for k in d.get("@x", []):
					o.erase(k)
				return o
			if d.has("@a") and a is Array:
				var o: Array = a.duplicate()
				var ch: Dictionary = d["@a"]
				for i in ch:
					o[int(i)] = patch(a[int(i)], ch[i])
				return o
			if d.has("@n") and d.size() == 1:
				return null
		return d

# ---------------------------------------------------------------- host
class Enc:
	var mode := "adaptive"
	var seq := 0
	var hist := {}         # seq -> full snapshot (without the per-frame events)
	var ack := -1          # the newest snapshot player 2 rebuilt
	var since_key := 9999
	var half := false      # link too slow or lossy: every second frame only
	var frame := 0
	# link, measured by ENet (0 when unknown)
	var rtt := 0.0         # ms
	var loss := 0.0        # 0..1
	# counters for the lobby line and the tests
	var keys := 0
	var deltas := 0
	var zipped := 0
	var sent_bytes := 0
	var full_bytes := 0    # what the same snapshots weigh as whole, uncompressed packets
	var last_size := 0
	var last_kind := ""
	var _win := []         # [msec, bytes] over the last second
	var _whole := 0        # size of a whole snapshot, measured now and then (it is only a figure for the lobby)
	var log := []          # [seq, events] player 2 has not confirmed: sent again, so a lost packet loses no sound

	func reset() -> void:
		_whole = 0; log = []
		seq = 0; hist = {}; ack = -1; since_key = 9999; half = false; frame = 0
		keys = 0; deltas = 0; zipped = 0; sent_bytes = 0; full_bytes = 0; _win = []

	## Bytes sent over the last second.
	func rate() -> int:
		var now := Time.get_ticks_msec()
		while not _win.is_empty() and now - int(_win[0][0]) > 1000:
			_win.pop_front()
		var n := 0
		for w in _win: n += int(w[1])
		return n

	## Full size / sent size: how much smaller the adaptive packets are.
	func ratio() -> float:
		return float(full_bytes) / maxf(1.0, float(sent_bytes))

	## Adapts to the link: called with ENet's round trip (ms) and packet loss (0..1).
	func link(rtt_ms: float, lost: float) -> void:
		rtt = rtt_ms
		loss = lost
		# hysteresis: drop to half rate on a bad link, come back only once it is clearly better
		if not half and (loss > .10 or rtt > 160.0 or rate() > 600000): half = true
		elif half and loss < .04 and rtt < 110.0 and rate() < 300000: half = false

	## This frame's packet, or an empty array when the adaptive mode skips the frame (half rate).
	## `events` (sounds, vibrations) are per frame and never part of a delta.
	## `meta`: extra fields of the packet: ts, the host's clock (ms), and iq, player 2's last input already used.
	func encode(s: Dictionary, events: Dictionary, meta := {}) -> PackedByteArray:
		frame += 1
		if mode == "adaptive" and half and frame % 2 == 1:
			return PackedByteArray()
		seq += 1
		var out: PackedByteArray
		if mode == "original":
			var pack := {t="snap", q=seq, b=-1, s=s, e=events}
			pack.merge(meta)
			out = var_to_bytes(pack)
			_whole = out.size()
			keys += 1
			last_kind = "raw"
		else:
			# serialising a whole snapshot costs more than everything else here: once a second is enough
			if _whole == 0 or seq % 30 == 0: _whole = var_to_bytes(s).size()
			hist[seq] = s
			hist.erase(seq - HIST)
			var key_every := KEY_EVERY_LOSSY if loss > .05 else KEY_EVERY
			var base := -1
			if ack >= 0 and hist.has(ack) and seq - ack <= MAX_AGE and since_key < key_every:
				base = ack
			var body: Dictionary
			if base >= 0:
				var d = Delta.diff(hist[base], s, 3)
				body = {b=base, d=d if d != null else {"@d": {}}, e=events}
				deltas += 1
				since_key += 1
			else:
				body = {b=-1, s=s, e=events}
				keys += 1
				since_key = 0
			if not meta.is_empty():
				while not log.is_empty() and (int(log[0][0]) <= ack or log.size() > REPEAT): log.pop_front()
				if not log.is_empty(): body["pe"] = log.duplicate()
				var again := {}
				for k in ["sfx", "hap", "pops"]:
					if events.get(k, []) is Array and not events.get(k, []).is_empty(): again[k] = events[k]
				if not again.is_empty(): log.append([seq, again])
			var raw := var_to_bytes(body)
			var c := 0
			var p := raw
			if raw.size() >= ZMIN:
				var z := raw.compress(ZSTD)
				if z.size() < raw.size() * ZGAIN:
					p = z
					c = 1
					zipped += 1
			var pack := {t="snap", q=seq, c=c, n=raw.size(), p=p, f=_whole}
			pack.merge(meta)
			out = var_to_bytes(pack)
			last_kind = ("key" if base < 0 else "delta") + ("+zstd" if c == 1 else "")
		full_bytes += _whole
		sent_bytes += out.size()
		last_size = out.size()
		_win.append([Time.get_ticks_msec(), out.size()])
		return out

# ---------------------------------------------------------------- guest
class Dec:
	const EVENTS := {"sfx": "sfx", "hap": "hap", "parts": "sp", "pops": "pp"}   # in the packet -> in the snapshot
	var store := {}        # seq -> full snapshot
	var last := -1         # newest snapshot rebuilt (sent back to the host as the ack)
	var mode := ""         # what the host sends: original / adaptive
	var got_bytes := 0
	var got := 0
	var missed := 0        # deltas whose base was gone (should not happen: the host only uses acked bases)
	var decode_us := 0     # time spent rebuilding the last snapshot
	var full_bytes := 0
	var ts := -1.0         # the last snapshot's time on the host's clock (-1: a host older than 1.26)
	var iq := -1           # my last input the host had used in it
	var _win := []

	func reset() -> void:
		ts = -1.0; iq = -1
		store = {}; last = -1; mode = ""; got_bytes = 0; got = 0; missed = 0; full_bytes = 0; _win = []

	func rate() -> int:
		var now := Time.get_ticks_msec()
		while not _win.is_empty() and now - int(_win[0][0]) > 1000:
			_win.pop_front()
		var n := 0
		for w in _win: n += int(w[1])
		return n

	func ratio() -> float:
		return float(full_bytes) / maxf(1.0, float(got_bytes))

	## A snapshot packet from the host (already turned into a Dictionary), its size on the wire in bytes.
	## Returns the full snapshot with this frame's sfx / hap, or null when it cannot be rebuilt or is old.
	func decode(m: Dictionary, size: int):
		var t0 := Time.get_ticks_usec()
		if size < 1 or size > MAX_FRAME or not m.get("q", last + 1) is int: return null
		var q := int(m.get("q", last + 1))   # snapshots from 1.24 and older carry no number
		if q <= last or q > 2147483647:
			return null
		got_bytes += size
		got += 1
		_win.append([Time.get_ticks_msec(), size])
		var body: Dictionary
		if m.has("p"):
			mode = "adaptive"
			if not m.get("f", size) is int or m.get("f", size) < 1 or m.get("f", size) > MAX_FRAME: return null
			var v = Packet.unpack(m.p, m.get("n"), m.get("c", 0), MAX_FRAME)
			if not (v is Dictionary):
				return null
			body = v
			full_bytes += int(m.get("f", size))
		elif m.has("s"):
			mode = "original"
			body = m
			full_bytes += size
		else:
			# a host older than 1.25: the snapshot itself, with its sounds inside
			mode = "original"
			full_bytes += size
			var s0: Dictionary = m.duplicate()
			body = {b=-1, s=s0, e={sfx=s0.get("sfx", []), hap=s0.get("hap", [])}}
			s0.erase("sfx"); s0.erase("hap")
		var full
		if not body.get("b", -1) is int or not body.get("e", {}) is Dictionary: return null
		var ev: Dictionary = body.get("e", {})
		for name in EVENTS:
			if not ev.get(name, []) is Array or ev.get(name, []).size() > 256: return null
		if not (m.get("ts", -1.0) is float) or not is_finite(m.get("ts", -1.0)) or not m.get("iq", -1) is int: return null
		var again = body.get("pe", [])
		if not again is Array or again.size() > REPEAT + 2: return null
		for x in again:
			if not x is Array or x.size() != 2 or not x[0] is int or not x[1] is Dictionary: return null
			for name in EVENTS:
				if not x[1].get(name, []) is Array or x[1].get(name, []).size() > 256: return null
		var b := int(body.get("b", -1))
		if b < 0:
			full = body.get("s")
		elif store.has(b):
			if not body.get("d") is Dictionary or not Delta.valid(store[b], body.d): return null
			full = Delta.patch(store[b], body.d)
		else:
			missed += 1
			return null
		if not (full is Dictionary):
			return null
		store[q] = full
		for k in store.keys():
			if int(k) <= q - KEEP: store.erase(k)
		var had := last
		last = q
		ts = m.get("ts", -1.0)
		iq = m.get("iq", -1)
		var s: Dictionary = full.duplicate()
		for name in EVENTS:
			var all: Array = []
			for x in again:   # what the lost packets carried
				if x[0] > had and x[0] < q: all.append_array(x[1].get(name, []))
			all.append_array(ev.get(name, []))
			if not all.is_empty() or name in ["sfx", "hap"]: s[EVENTS[name]] = all
		decode_us = Time.get_ticks_usec() - t0
		return s
