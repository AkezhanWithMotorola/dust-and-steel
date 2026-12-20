class_name ApkSign
## Reads the signing certificate of an APK without Android APIs: the APK Signature Scheme v2/v3 block sits
## between the zip entries and the central directory. Android installs an update only when its certificate
## matches the installed app's, so the updater compares the two before it starts the installer.
##
## cert_sha256(path) -> lowercase hex SHA-256 of the first signer's certificate (what `apksigner verify
## --print-certs` calls "certificate SHA-256 digest"), or "" when the file has no v2/v3 signature.

const MAGIC := "APK Sig Block 42"
const IDS := [0xf05368c0, 0x1b93ad61, 0x7109871a]   # v3, v3.1, v2: any of them names the same signer

static func cert_sha256(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var size := f.get_length()
	if size < 22:
		return ""
	# end of central directory: the last 0x06054b50 within 64 KiB + 22 bytes of the end
	var tail_n: int = mini(size, 65557)
	f.seek(size - tail_n)
	var tail := f.get_buffer(tail_n)
	var eocd := -1
	for i in range(tail_n - 22, -1, -1):
		if tail[i] == 0x50 and tail[i + 1] == 0x4b and tail[i + 2] == 0x05 and tail[i + 3] == 0x06:
			eocd = i
			break
	if eocd < 0:
		return ""
	var cd_off: int = tail.decode_u32(eocd + 16)
	if cd_off < 32 or cd_off > size:
		return ""
	# the block ends right before the central directory: uint64 size, then the 16-byte magic
	f.seek(cd_off - 24)
	var foot := f.get_buffer(24)
	if foot.slice(8).get_string_from_ascii() != MAGIC:
		return ""
	var blk_size: int = foot.decode_u64(0)
	if blk_size < 24 or blk_size > cd_off - 8 or blk_size > 16 << 20:
		return ""
	f.seek(cd_off - blk_size - 8)
	var blk := f.get_buffer(blk_size + 8)
	var pairs := {}
	var p := 8
	var end: int = blk.size() - 24
	while p + 12 <= end:
		var n: int = blk.decode_u64(p)
		if n < 4 or p + 8 + n > end:
			break
		pairs[blk.decode_u32(p + 8)] = blk.slice(p + 12, p + 8 + n)
		p += 8 + n
	for id in IDS:
		if pairs.has(id):
			var der := _first_cert(pairs[id])
			if der.size() > 0:
				var h := HashingContext.new()
				h.start(HashingContext.HASH_SHA256)
				h.update(der)
				return h.finish().hex_encode()
	return ""

## signers (len-prefixed list) -> first signer -> signed data -> digests, certificates -> first certificate
static func _first_cert(v: PackedByteArray) -> PackedByteArray:
	var r := _seq(v, 0)            # the list of signers
	if r.is_empty(): return PackedByteArray()
	var signer := _seq(r, 0)       # first signer
	if signer.is_empty(): return PackedByteArray()
	var signed := _seq(signer, 0)  # its signed data
	if signed.size() < 8: return PackedByteArray()
	var dig_n: int = signed.decode_u32(0)
	if 4 + dig_n + 4 > signed.size(): return PackedByteArray()
	var certs := _seq(signed, 4 + dig_n)
	return _seq(certs, 0)

## The length-prefixed (uint32 little endian) item that starts at `at`.
static func _seq(b: PackedByteArray, at: int) -> PackedByteArray:
	if at + 4 > b.size(): return PackedByteArray()
	var n: int = b.decode_u32(at)
	if n <= 0 or at + 4 + n > b.size(): return PackedByteArray()
	return b.slice(at + 4, at + 4 + n)
