class_name QrCodeGenerator
extends RefCounted

# Pure-GDScript ISO/IEC 18004 QR Code encoder (Byte mode, ECC Level M, Versions 1..6).
# Generates crisp offline invite QR images without external services or libraries.

const INVITE_PREFIX := "NEXUSAR"

# Table per version (1..6) for ECC Level M:
# [total_codewords, ecc_per_block, blocks_g1, data_g1, blocks_g2, data_g2, align_centers]
const VERSION_TABLE: Dictionary = {
	1: [26, 10, 1, 16, 0, 0, []],
	2: [44, 16, 1, 28, 0, 0, [6, 18]],
	3: [70, 26, 1, 44, 0, 0, [6, 22]],
	4: [100, 18, 2, 32, 0, 0, [6, 26]],
	5: [134, 24, 2, 43, 0, 0, [6, 30]],
	6: [172, 16, 4, 27, 0, 0, [6, 34]],
}

static var _gf_exp := PackedInt32Array()
static var _gf_log := PackedInt32Array()

## Builds an offline invite payload. NEVER includes room password!
static func build_invite_payload(room_code: String, ip: String, port: int, has_password: bool) -> String:
	return "%s|v1|%s|%s|%d|%d" % [
		INVITE_PREFIX,
		room_code.strip_edges().to_upper(),
		ip.strip_edges(),
		port,
		1 if has_password else 0,
	]

## Parses an invite payload; returns { valid, room_code, ip, port, has_password, error }
static func parse_invite_payload(raw: String) -> Dictionary:
	var s := raw.strip_edges()
	var parts := s.split("|")
	if parts.size() < 5 or parts[0] != INVITE_PREFIX:
		return {"valid": false, "error": "Convite QR inválido para o NEXUS AR."}
	if parts[1] != "v1":
		return {"valid": false, "error": "Versão de convite incompatível."}
	var code := parts[2].strip_edges().to_upper()
	var ip := parts[3].strip_edges()
	var port := int(parts[4])
	var has_pw := (parts.size() >= 6 and int(parts[5]) == 1)
	if ip.is_empty() or port < 1024 or port > 65535:
		return {"valid": false, "error": "Endereço IP ou porta inválidos no convite."}
	return {
		"valid": true,
		"room_code": code,
		"ip": ip,
		"port": port,
		"has_password": has_pw,
		"error": "",
	}

static func _init_gf() -> void:
	if _gf_exp.size() == 512:
		return
	_gf_exp.resize(512)
	_gf_log.resize(256)
	var x := 1
	for i in range(255):
		_gf_exp[i] = x
		_gf_log[x] = i
		x <<= 1
		if (x & 0x100) != 0:
			x ^= 0x11d
	for i in range(255, 512):
		_gf_exp[i] = _gf_exp[i - 255]

static func _gf_mul(a: int, b: int) -> int:
	if a == 0 or b == 0:
		return 0
	return _gf_exp[_gf_log[a] + _gf_log[b]]

static func _rs_generator(degree: int) -> PackedInt32Array:
	var poly := PackedInt32Array([1])
	for i in range(degree):
		var next := PackedInt32Array()
		next.resize(poly.size() + 1)
		var root := _gf_exp[i]
		for j in range(poly.size()):
			next[j] ^= poly[j]
			next[j + 1] ^= _gf_mul(poly[j], root)
		poly = next
	return poly

static func _rs_encode(data: PackedByteArray, ecc_len: int) -> PackedByteArray:
	var gen := _rs_generator(ecc_len)
	var rem := PackedByteArray()
	rem.resize(ecc_len)
	for b in data:
		var factor := b ^ rem[0]
		for i in range(ecc_len - 1):
			rem[i] = rem[i + 1]
		rem[ecc_len - 1] = 0
		if factor != 0:
			for i in range(ecc_len):
				rem[i] ^= _gf_mul(gen[i + 1], factor)
	return rem

static func generate_qr_image(text: String, pixel_size: int = 280, quiet_zone: int = 4) -> Image:
	_init_gf()
	var bytes := text.to_utf8_buffer()
	var ver := _pick_version(bytes.size())
	if ver < 0:
		# Truncate gracefully if an unusually huge string is passed
		bytes = bytes.slice(0, 100)
		ver = 6
	var matrix := _build_matrix(bytes, ver)
	var dim := matrix.size()
	var total := dim + quiet_zone * 2
	var scale := maxi(2, int(pixel_size / total))
	var out_dim := total * scale
	var img := Image.create(out_dim, out_dim, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for y in range(dim):
		var row: PackedByteArray = matrix[y]
		for x in range(dim):
			if row[x] == 1:
				img.fill_rect(Rect2i((x + quiet_zone) * scale, (y + quiet_zone) * scale, scale, scale), Color(0.027, 0.075, 0.122, 1.0))
	return img

static func generate_qr_texture(text: String, pixel_size: int = 280) -> ImageTexture:
	return ImageTexture.create_from_image(generate_qr_image(text, pixel_size))

static func _pick_version(byte_len: int) -> int:
	for v in range(1, 7):
		var info: Array = VERSION_TABLE[v]
		var total_data: int = info[2] * info[3] + info[4] * info[5]
		# Byte mode header (4 bits) + char count (8 bits) + terminator <= 2 bytes overhead
		if byte_len + 2 <= total_data:
			return v
	return -1

static func _build_matrix(payload: PackedByteArray, ver: int) -> Array:
	var info: Array = VERSION_TABLE[ver]
	var ecc_per_block: int = info[1]
	var blocks_g1: int = info[2]
	var data_g1: int = info[3]
	var total_data: int = blocks_g1 * data_g1
	var align_pos: Array = info[6]
	var dim := ver * 4 + 17

	# 1. Encode bit stream (Mode 0100 = Byte, 8-bit length, payload, terminator, pad bytes)
	var bits: Array[int] = []
	_append_bits(bits, 0b0100, 4)
	_append_bits(bits, payload.size(), 8)
	for b in payload:
		_append_bits(bits, b, 8)
	var max_bits := total_data * 8
	var term := mini(4, max_bits - bits.size())
	_append_bits(bits, 0, term)
	while bits.size() % 8 != 0:
		bits.append(0)
	var data_cw := PackedByteArray()
	for i in range(0, bits.size(), 8):
		var val := 0
		for j in range(8):
			val = (val << 1) | bits[i + j]
		data_cw.append(val)
	var pad_toggle := 0
	while data_cw.size() < total_data:
		data_cw.append(0xEC if pad_toggle == 0 else 0x11)
		pad_toggle = 1 - pad_toggle

	# 2. Split into blocks, compute RS ECC, interleave
	var data_blocks: Array = []
	var ecc_blocks: Array = []
	var offset := 0
	for _b in range(blocks_g1):
		var blk := data_cw.slice(offset, offset + data_g1)
		offset += data_g1
		data_blocks.append(blk)
		ecc_blocks.append(_rs_encode(blk, ecc_per_block))

	var final_bytes := PackedByteArray()
	for i in range(data_g1):
		for blk in data_blocks:
			final_bytes.append(blk[i])
	for i in range(ecc_per_block):
		for eblk in ecc_blocks:
			final_bytes.append(eblk[i])

	# 3. Allocate matrix & function mask
	var mat: Array = []
	var is_func: Array = []
	for _y in range(dim):
		var r := PackedByteArray(); r.resize(dim); mat.append(r)
		var f := PackedByteArray(); f.resize(dim); is_func.append(f)

	# Finder patterns + separators
	_place_finder(mat, is_func, 0, 0, dim)
	_place_finder(mat, is_func, dim - 7, 0, dim)
	_place_finder(mat, is_func, 0, dim - 7, dim)

	# Timing patterns
	for i in range(8, dim - 8):
		var bit := 1 if (i % 2 == 0) else 0
		mat[6][i] = bit; is_func[6][i] = 1
		mat[i][6] = bit; is_func[i][6] = 1

	# Alignment patterns
	for ay in align_pos:
		for ax in align_pos:
			if (ax == 6 and ay == 6) or (ax == 6 and ay == dim - 7) or (ax == dim - 7 and ay == 6):
				continue
			_place_alignment(mat, is_func, ax, ay)

	# Dark module + reserve format info cells
	mat[dim - 8][8] = 1; is_func[dim - 8][8] = 1
	for i in range(9):
		if i != 6:
			is_func[8][i] = 1
			is_func[i][8] = 1
	for i in range(8):
		is_func[8][dim - 1 - i] = 1
		is_func[dim - 1 - i][8] = 1

	# 4. Place data bits in upward/downward zig-zag columns
	var bit_idx := 0
	var total_bits := final_bytes.size() * 8
	var x := dim - 1
	var upward := true
	while x > 0:
		if x == 6:
			x -= 1
		for step in range(dim):
			var y := (dim - 1 - step) if upward else step
			for dx in range(2):
				var cx := x - dx
				if is_func[y][cx] == 1:
					continue
				var bval := 0
				if bit_idx < total_bits:
					bval = (final_bytes[bit_idx >> 3] >> (7 - (bit_idx & 7))) & 1
					bit_idx += 1
				# Apply Mask 0: (y + cx) % 2 == 0
				if ((y + cx) & 1) == 0:
					bval ^= 1
				mat[y][cx] = bval
		upward = not upward
		x -= 2

	# 5. Write format info for ECC Level M (00) + Mask 0 (000) -> 5-bit data = 00000 -> BCH+XOR = 0x5412
	var fmt_bits := 0x5412
	for i in range(6):
		var bit := (fmt_bits >> i) & 1
		mat[8][i] = bit
		mat[dim - 1 - i][8] = bit
	mat[8][7] = (fmt_bits >> 6) & 1
	mat[8][8] = (fmt_bits >> 7) & 1
	mat[7][8] = (fmt_bits >> 8) & 1
	for i in range(9, 15):
		mat[14 - i][8] = (fmt_bits >> i) & 1
	for i in range(8):
		mat[8][dim - 8 + i] = (fmt_bits >> (7 - i)) & 1
	mat[dim - 7][8] = (fmt_bits >> 6) & 1
	mat[dim - 8][8] = 1

	return mat

static func _append_bits(arr: Array[int], val: int, count: int) -> void:
	for i in range(count - 1, -1, -1):
		arr.append((val >> i) & 1)

static func _place_finder(mat: Array, is_func: Array, ox: int, oy: int, dim: int) -> void:
	for dy in range(-1, 8):
		for dx in range(-1, 8):
			var x := ox + dx
			var y := oy + dy
			if x < 0 or y < 0 or x >= dim or y >= dim:
				continue
			is_func[y][x] = 1
			if dx == -1 or dy == -1 or dx == 7 or dy == 7:
				mat[y][x] = 0
			elif dx == 0 or dx == 6 or dy == 0 or dy == 6 or (dx >= 2 and dx <= 4 and dy >= 2 and dy <= 4):
				mat[y][x] = 1
			else:
				mat[y][x] = 0

static func _place_alignment(mat: Array, is_func: Array, cx: int, cy: int) -> void:
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var x := cx + dx
			var y := cy + dy
			is_func[y][x] = 1
			if abs(dx) == 2 or abs(dy) == 2 or (dx == 0 and dy == 0):
				mat[y][x] = 1
			else:
				mat[y][x] = 0
