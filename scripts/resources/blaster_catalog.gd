class_name BlasterCatalog
extends RefCounted

const ORDER: Array[String] = ["pulse", "volt", "nova", "orbit", "titan", "spectra"]

static var _cache: Dictionary = {}

static func get_all() -> Array[BlasterResource]:
	var list: Array[BlasterResource] = []
	for id in ORDER:
		var res := get_blaster(id)
		if res != null:
			list.append(res)
	return list

static func get_blaster(id: String) -> BlasterResource:
	var key := id.to_lower()
	if not ORDER.has(key):
		key = "pulse"
	if _cache.has(key):
		return _cache[key]
	var path := "res://resources/blasters/%s.tres" % key
	if ResourceLoader.exists(path):
		var loaded := load(path) as BlasterResource
		if loaded != null:
			_cache[key] = loaded
			return loaded
	var fallback := BlasterResource.new()
	_cache[key] = fallback
	return fallback

static func get_graphics_profile(id: String) -> GraphicsProfileResource:
	var key := id.to_lower()
	if key not in ["low", "medium", "high", "ultra"]:
		key = "medium"
	var path := "res://resources/graphics/%s.tres" % key
	if ResourceLoader.exists(path):
		var g := load(path) as GraphicsProfileResource
		if g != null:
			return g
	return GraphicsProfileResource.new()

static func get_default_scoring() -> ScoringConfigResource:
	var path := "res://resources/scoring/default_scoring.tres"
	if ResourceLoader.exists(path):
		var s := load(path) as ScoringConfigResource
		if s != null:
			return s
	return ScoringConfigResource.new()
