class_name AprilTag36h11
extends RefCounted

# Official AprilRobotics tag36h11 first 24 codes (v3.4.5, BSD-2-Clause)
const CODES: Array[int] = [
	0x0000000d7e00984b, 0x0000000dda664ca7, 0x0000000dc4a1c821, 0x0000000e17b470e9,
	0x0000000ef91d01b1, 0x0000000f429cdd73, 0x000000005da29225, 0x00000001106cba43,
	0x0000000223bed79d, 0x000000021f51213c, 0x000000033eb19ca6, 0x00000003f76eb0f8,
	0x0000000469a97414, 0x000000045dcfe0b0, 0x00000004a6465f72, 0x000000051801db96,
	0x00000005eb946b4e, 0x000000068a7cc2ec, 0x00000006f0ba2652, 0x000000078765559d,
	0x000000087b83d129, 0x000000086cc4a5c5, 0x00000008b64df90f, 0x00000009c577b611,
]

# Official bit coordinates inside 8x8 black-bordered tag (indices 1..6)
const BIT_X: Array[int] = [
	1, 2, 3, 4, 5, 2, 3, 4, 3,
	6, 6, 6, 6, 6, 5, 5, 5, 4,
	6, 5, 4, 3, 2, 5, 4, 3, 4,
	1, 1, 1, 1, 1, 2, 2, 2, 3,
]
const BIT_Y: Array[int] = [
	1, 1, 1, 1, 1, 2, 2, 2, 3,
	1, 2, 3, 4, 5, 2, 3, 4, 3,
	6, 6, 6, 6, 6, 5, 5, 5, 4,
	6, 5, 4, 3, 2, 5, 4, 3, 4,
]

const MAX_HAMMING: int = 2
const MIN_MARGIN: int = 4

static var _rot_codes_initialized: bool = false
static var _rot_codes: Array = [] # Array of 24 entries, each [rot0, rot90, rot180, rot270]

static func _ensure_rot_table() -> void:
	if _rot_codes_initialized:
		return
	_rot_codes.clear()
	for id in range(CODES.size()):
		var c0: int = CODES[id]
		var r1: int = _rotate_code_90(c0)
		var r2: int = _rotate_code_90(r1)
		var r3: int = _rotate_code_90(r2)
		_rot_codes.append([c0, r1, r2, r3])
	_rot_codes_initialized = true

static func _rotate_code_90(code: int) -> int:
	# Build 6x6 grid (0..5), rotate 90 deg CW: (x, y) -> (5 - y, x), pack back in BIT_X/BIT_Y order
	var g := PackedInt32Array()
	g.resize(36)
	for i in range(36):
		var bx := BIT_X[i] - 1
		var by := BIT_Y[i] - 1
		g[by * 6 + bx] = (code >> (35 - i)) & 1
	var out: int = 0
	for i in range(36):
		var nx := BIT_X[i] - 1
		var ny := BIT_Y[i] - 1
		# Source cell that maps to (nx, ny) under CW 90 deg rotation: ox = ny, oy = 5 - nx
		var ox := ny
		var oy := 5 - nx
		var bit := g[oy * 6 + ox]
		out = (out << 1) | bit
	return out

static func popcount36(v: int) -> int:
	var n: int = v & 0xFFFFFFFFF
	var c: int = 0
	while n != 0:
		n &= (n - 1)
		c += 1
	return c

static func get_tag_grid(tag_id: int) -> Array:
	var idx := clampi(tag_id, 0, CODES.size() - 1)
	var code: int = CODES[idx]
	var grid: Array = []
	for y in range(10):
		var row: Array[int] = []
		for x in range(10):
			if y == 0 or y == 9 or x == 0 or x == 9:
				row.append(1) # White outer quiet zone
			else:
				row.append(0) # Black border
		grid.append(row)
	for i in range(36):
		var bit := (code >> (35 - i)) & 1
		grid[BIT_Y[i] + 1][BIT_X[i] + 1] = bit
	return grid

static func generate_tag_image(tag_id: int, pixel_size: int = 320, with_header: bool = false) -> Image:
	var grid := get_tag_grid(tag_id)
	var cell := maxi(4, int(pixel_size / 10))
	var tag_dim := cell * 10
	var pad_top := int(cell * 1.4) if with_header else 0
	var pad_bot := int(cell * 1.0) if with_header else 0
	var img := Image.create(tag_dim, tag_dim + pad_top + pad_bot, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	if with_header:
		img.fill_rect(Rect2i(0, 0, tag_dim, pad_top), Color(0.027, 0.075, 0.122, 1.0))
		img.fill_rect(Rect2i(0, pad_top - 4, tag_dim, 4), Color(1.0, 0.396, 0.051, 1.0))
		img.fill_rect(Rect2i(0, pad_top + tag_dim, tag_dim, pad_bot), Color(0.063, 0.165, 0.231, 1.0))
		img.fill_rect(Rect2i(0, pad_top + tag_dim, tag_dim, 4), Color(0.0, 0.898, 0.937, 1.0))
	for gy in range(10):
		for gx in range(10):
			if grid[gy][gx] == 0:
				img.fill_rect(Rect2i(gx * cell, pad_top + gy * cell, cell, cell), Color.BLACK)
	return img

static func decode_bits(raw_code: int) -> Dictionary:
	_ensure_rot_table()
	var best_id := -1
	var best_rot := 0
	var best_ham := 99
	var second_ham := 99
	for id in range(_rot_codes.size()):
		var rots: Array = _rot_codes[id]
		for r in range(4):
			var h := popcount36(raw_code ^ int(rots[r]))
			if h < best_ham:
				if id != best_id:
					second_ham = best_ham
				best_ham = h
				best_id = id
				best_rot = r
			elif id != best_id and h < second_ham:
				second_ham = h
	if best_id >= 0 and best_ham <= MAX_HAMMING and (second_ham - best_ham) >= MIN_MARGIN:
		return {
			"valid": true,
			"tag_id": best_id,
			"rotation_idx": best_rot,
			"hamming": best_ham,
			"confidence": clampf(1.0 - float(best_ham) * 0.15, 0.55, 1.0),
		}
	return {"valid": false}

## Detects all AprilTag tag36h11 markers in an Image.
## Downscales internally to max_width for predictable mobile performance without losing quad accuracy.
static func detect_in_image(src_img: Image, max_width: int = 240) -> Array[Dictionary]:
	_ensure_rot_table()
	var results: Array[Dictionary] = []
	if src_img == null or src_img.is_empty():
		return results
	var img := src_img
	if img.is_compressed():
		img = img.duplicate()
		img.decompress()
	var sw := img.get_width()
	var sh := img.get_height()
	if sw < 24 or sh < 24:
		return results

	var work_w := sw
	var work_h := sh
	if sw > max_width:
		var scale := float(max_width) / float(sw)
		work_w = max_width
		work_h = maxi(24, int(round(float(sh) * scale)))
		img = img.duplicate()
		img.resize(work_w, work_h, Image.INTERPOLATE_BILINEAR)

	# 1. Convert to grayscale luma PackedByteArray
	var gray := _to_grayscale(img, work_w, work_h)

	# 2. Fast adaptive threshold via integral image (handles shadows & bright outdoors)
	var binary := _adaptive_threshold(gray, work_w, work_h, maxi(7, int(work_w / 14)), 14)

	# 3. Connected components on DARK pixels (black border of AprilTag)
	var visited := PackedByteArray()
	visited.resize(work_w * work_h)
	var min_area := maxi(36, int((work_w * work_h) * 0.0008))
	var max_area := int((work_w * work_h) * 0.65)
	var queue := PackedInt32Array()
	queue.resize(work_w * work_h)

	var seen_centers: Array[Vector2] = []

	for sy in range(1, work_h - 1):
		var row_off := sy * work_w
		for sx in range(1, work_w - 1):
			var start_idx := row_off + sx
			if binary[start_idx] == 0 or visited[start_idx] != 0:
				continue
			# BFS component
			var q_head := 0
			var q_tail := 0
			queue[q_tail] = start_idx
			q_tail += 1
			visited[start_idx] = 1

			var min_x := sx
			var max_x := sx
			var min_y := sy
			var max_y := sy
			var min_sum := sx + sy
			var max_sum := sx + sy
			var min_diff := sx - sy
			var max_diff := sx - sy
			var tl := Vector2(sx, sy)
			var br := Vector2(sx, sy)
			var bl := Vector2(sx, sy)
			var tr := Vector2(sx, sy)
			var touches_edge := false

			while q_head < q_tail:
				var cur := queue[q_head]
				q_head += 1
				var cx := cur % work_w
				var cy := int(cur / work_w)
				if cx <= 1 or cy <= 1 or cx >= work_w - 2 or cy >= work_h - 2:
					touches_edge = true
				if cx < min_x: min_x = cx
				if cx > max_x: max_x = cx
				if cy < min_y: min_y = cy
				if cy > max_y: max_y = cy
				var s_xy := cx + cy
				var d_xy := cx - cy
				if s_xy < min_sum:
					min_sum = s_xy
					tl = Vector2(cx, cy)
				if s_xy > max_sum:
					max_sum = s_xy
					br = Vector2(cx, cy)
				if d_xy > max_diff:
					max_diff = d_xy
					tr = Vector2(cx, cy)
				if d_xy < min_diff:
					min_diff = d_xy
					bl = Vector2(cx, cy)

				# 4-connected neighbors
				if cx > 0:
					var n1 := cur - 1
					if binary[n1] != 0 and visited[n1] == 0:
						visited[n1] = 1
						queue[q_tail] = n1
						q_tail += 1
				if cx + 1 < work_w:
					var n2 := cur + 1
					if binary[n2] != 0 and visited[n2] == 0:
						visited[n2] = 1
						queue[q_tail] = n2
						q_tail += 1
				if cy > 0:
					var n3 := cur - work_w
					if binary[n3] != 0 and visited[n3] == 0:
						visited[n3] = 1
						queue[q_tail] = n3
						q_tail += 1
				if cy + 1 < work_h:
					var n4 := cur + work_w
					if binary[n4] != 0 and visited[n4] == 0:
						visited[n4] = 1
						queue[q_tail] = n4
						q_tail += 1

			if touches_edge or q_tail < min_area or q_tail > max_area:
				continue
			var bw := max_x - min_x + 1
			var bh := max_y - min_y + 1
			if bw < 14 or bh < 14:
				continue
			var aspect := float(bw) / float(bh)
			if aspect < 0.42 or aspect > 2.4:
				continue

			# Evaluate two quad candidates: extremal-diagonal quad (handles rotated tags) AND axis-aligned bbox (handles straight-on tags)
			var candidates := [
				[tl, tr, br, bl],
				[Vector2(min_x, min_y), Vector2(max_x, min_y), Vector2(max_x, max_y), Vector2(min_x, max_y)],
			]
			var decoded_hit: Dictionary = {}
			for quad in candidates:
				if not _is_valid_convex_quad(quad):
					continue
				var attempt := _sample_and_decode_quad(gray, work_w, work_h, quad)
				if bool(attempt.get("valid", false)):
					decoded_hit = attempt
					decoded_hit["quad"] = quad
					break
			if decoded_hit.is_empty():
				continue

			var quad_pts: Array = decoded_hit["quad"]
			var p0: Vector2 = quad_pts[0]
			var p1: Vector2 = quad_pts[1]
			var p2: Vector2 = quad_pts[2]
			var p3: Vector2 = quad_pts[3]
			var center: Vector2 = (p0 + p1 + p2 + p3) * 0.25
			var center_norm := Vector2(center.x / float(work_w), center.y / float(work_h))
			# Deduplicate near-identical spatial detections
			var dup := false
			for sc in seen_centers:
				if sc.distance_to(center_norm) < 0.04:
					dup = true
					break
			if dup:
				continue
			seen_centers.append(center_norm)

			var corners_norm: Array[Vector2] = []
			for pt in quad_pts:
				corners_norm.append(Vector2(pt.x / float(work_w), pt.y / float(work_h)))
			var diag1 := corners_norm[0].distance_to(corners_norm[2])
			var diag2 := corners_norm[1].distance_to(corners_norm[3])
			var radius_norm := maxf(diag1, diag2) * 0.55

			results.append({
				"tag_id": int(decoded_hit["tag_id"]),
				"corners_norm": corners_norm,
				"center_norm": center_norm,
				"radius_norm": radius_norm,
				"hamming": int(decoded_hit["hamming"]),
				"confidence": float(decoded_hit["confidence"]),
				"rotation_idx": int(decoded_hit["rotation_idx"]),
			})
	return results

static func _to_grayscale(img: Image, w: int, h: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * h)
	var fmt := img.get_format()
	var data := img.get_data()
	if fmt == Image.FORMAT_L8:
		return data
	elif fmt == Image.FORMAT_RGBA8 and data.size() >= w * h * 4:
		for i in range(w * h):
			var p := i * 4
			out[i] = (int(data[p]) * 77 + int(data[p + 1]) * 150 + int(data[p + 2]) * 29) >> 8
	elif fmt == Image.FORMAT_RGB8 and data.size() >= w * h * 3:
		for i in range(w * h):
			var p := i * 3
			out[i] = (int(data[p]) * 77 + int(data[p + 1]) * 150 + int(data[p + 2]) * 29) >> 8
	else:
		for y in range(h):
			for x in range(w):
				var c := img.get_pixel(x, y)
				out[y * w + x] = int(clampf(c.get_luminance() * 255.0, 0.0, 255.0))
	return out

static func _adaptive_threshold(gray: PackedByteArray, w: int, h: int, radius: int, bias: int) -> PackedByteArray:
	# 2D integral image for O(1) local mean per pixel
	var iw := w + 1
	var integral := PackedInt64Array()
	integral.resize(iw * (h + 1))
	for y in range(h):
		var row_sum: int = 0
		var src_off := y * w
		var dst_off := (y + 1) * iw
		var prev_off := y * iw
		for x in range(w):
			row_sum += gray[src_off + x]
			integral[dst_off + x + 1] = integral[prev_off + x + 1] + row_sum

	var bin := PackedByteArray()
	bin.resize(w * h)
	for y in range(h):
		var y0 := maxi(0, y - radius)
		var y1 := mini(h, y + radius + 1)
		var r0 := y0 * iw
		var r1 := y1 * iw
		var row_off := y * w
		for x in range(w):
			var x0 := maxi(0, x - radius)
			var x1 := mini(w, x + radius + 1)
			var area := (x1 - x0) * (y1 - y0)
			var s := integral[r1 + x1] - integral[r0 + x1] - integral[r1 + x0] + integral[r0 + x0]
			var mean_val := int(s / maxi(1, area))
			# 1 = dark pixel (part of black tag border)
			bin[row_off + x] = 1 if gray[row_off + x] < (mean_val - bias) else 0
	return bin

static func _is_valid_convex_quad(q: Array) -> bool:
	var p0: Vector2 = q[0]
	var p1: Vector2 = q[1]
	var p2: Vector2 = q[2]
	var p3: Vector2 = q[3]
	if p0.distance_to(p1) < 10.0 or p1.distance_to(p2) < 10.0 or p2.distance_to(p3) < 10.0 or p3.distance_to(p0) < 10.0:
		return false
	var c0 := (p1 - p0).cross(p2 - p1)
	var c1 := (p2 - p1).cross(p3 - p2)
	var c2 := (p3 - p2).cross(p0 - p3)
	var c3 := (p0 - p3).cross(p1 - p0)
	var pos := (c0 > 20.0 and c1 > 20.0 and c2 > 20.0 and c3 > 20.0)
	var neg := (c0 < -20.0 and c1 < -20.0 and c2 < -20.0 and c3 < -20.0)
	return pos or neg

static func _compute_homography(dst: Array) -> PackedFloat64Array:
	# Maps unit square (0,0),(1,0),(1,1),(0,1) -> dst[0..3]
	var x0: float = dst[0].x; var y0: float = dst[0].y
	var x1: float = dst[1].x; var y1: float = dst[1].y
	var x2: float = dst[2].x; var y2: float = dst[2].y
	var x3: float = dst[3].x; var y3: float = dst[3].y
	var dx1 := x1 - x2
	var dx2 := x3 - x2
	var dx3 := x0 - x1 + x2 - x3
	var dy1 := y1 - y2
	var dy2 := y3 - y2
	var dy3 := y0 - y1 + y2 - y3
	var det := dx1 * dy2 - dx2 * dy1
	if absf(det) < 1e-6:
		return PackedFloat64Array()
	var g := (dx3 * dy2 - dx2 * dy3) / det
	var h := (dx1 * dy3 - dx3 * dy1) / det
	var a := x1 - x0 + g * x1
	var b := x3 - x0 + h * x3
	var c := x0
	var d := y1 - y0 + g * y1
	var e := y3 - y0 + h * y3
	var f := y0
	return PackedFloat64Array([a, b, c, d, e, f, g, h, 1.0])

static func _sample_bilinear(gray: PackedByteArray, w: int, h: int, fx: float, fy: float) -> float:
	var x0 := clampi(int(floor(fx)), 0, w - 1)
	var y0 := clampi(int(floor(fy)), 0, h - 1)
	var x1 := mini(x0 + 1, w - 1)
	var y1 := mini(y0 + 1, h - 1)
	var tx := clampf(fx - float(x0), 0.0, 1.0)
	var ty := clampf(fy - float(y0), 0.0, 1.0)
	var v00 := float(gray[y0 * w + x0])
	var v10 := float(gray[y0 * w + x1])
	var v01 := float(gray[y1 * w + x0])
	var v11 := float(gray[y1 * w + x1])
	return lerpf(lerpf(v00, v10, tx), lerpf(v01, v11, tx), ty)

static func _sample_and_decode_quad(gray: PackedByteArray, w: int, h: int, quad: Array) -> Dictionary:
	var H := _compute_homography(quad)
	if H.is_empty():
		return {"valid": false}

	# Sample 8x8 cells in quad (0..7) plus white quiet zone ring outside (-0.5 and 8.5)
	var cells := PackedFloat32Array()
	cells.resize(64)
	var border_sum := 0.0
	var border_cnt := 0
	var min_v := 255.0
	var max_v := 0.0

	for gy in range(8):
		var v := (float(gy) + 0.5) / 8.0
		for gx in range(8):
			var u := (float(gx) + 0.5) / 8.0
			var denom := H[6] * u + H[7] * v + 1.0
			if absf(denom) < 1e-5:
				return {"valid": false}
			var px := (H[0] * u + H[1] * v + H[2]) / denom
			var py := (H[3] * u + H[4] * v + H[5]) / denom
			var val := _sample_bilinear(gray, w, h, px, py)
			cells[gy * 8 + gx] = val
			if val < min_v: min_v = val
			if val > max_v: max_v = val
			if gx == 0 or gx == 7 or gy == 0 or gy == 7:
				border_sum += val
				border_cnt += 1

	# Require reasonable contrast inside tag
	if (max_v - min_v) < 38.0:
		return {"valid": false}
	var thresh := (min_v + max_v) * 0.5

	# Outer 8x8 border must be predominantly dark
	var dark_border_cells := 0
	for gy in range(8):
		for gx in range(8):
			if gx == 0 or gx == 7 or gy == 0 or gy == 7:
				if cells[gy * 8 + gx] <= thresh + 10.0:
					dark_border_cells += 1
	if dark_border_cells < 24: # out of 28 border cells
		return {"valid": false}

	# Check white quiet zone outside the black border (at least 50% brighter than dark border mean)
	var border_mean := border_sum / float(maxi(1, border_cnt))
	var quiet_bright := 0
	var quiet_samples := [
		Vector2(-0.5, 2.0), Vector2(-0.5, 6.0), Vector2(8.5, 2.0), Vector2(8.5, 6.0),
		Vector2(2.0, -0.5), Vector2(6.0, -0.5), Vector2(2.0, 8.5), Vector2(6.0, 8.5),
	]
	for qs in quiet_samples:
		var u: float = qs.x / 8.0
		var v: float = qs.y / 8.0
		var denom := H[6] * u + H[7] * v + 1.0
		if absf(denom) < 1e-5:
			continue
		var px := (H[0] * u + H[1] * v + H[2]) / denom
		var py := (H[3] * u + H[4] * v + H[5]) / denom
		if px >= 0 and px < w and py >= 0 and py < h:
			if _sample_bilinear(gray, w, h, px, py) > border_mean + 24.0:
				quiet_bright += 1
	if quiet_bright < 5:
		return {"valid": false}

	# Extract 36 data bits in official BIT_X/BIT_Y order
	var raw_code: int = 0
	for i in range(36):
		var cval := cells[BIT_Y[i] * 8 + BIT_X[i]]
		var bit := 1 if cval >= thresh else 0
		raw_code = (raw_code << 1) | bit

	var decoded := decode_bits(raw_code)
	if bool(decoded.get("valid", false)):
		return decoded

	# Also test mirrored horizontal bit extraction in case a test card was mirrored
	var mirrored_code: int = 0
	for i in range(36):
		var cval := cells[BIT_Y[i] * 8 + (7 - BIT_X[i])]
		var bit := 1 if cval >= thresh else 0
		mirrored_code = (mirrored_code << 1) | bit
	return decode_bits(mirrored_code)
