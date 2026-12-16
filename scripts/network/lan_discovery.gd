class_name LanDiscovery
extends Node

signal rooms_updated(rooms: Array[Dictionary])

const DISCOVERY_PORT: int = 45910
const ROOM_STALE_MS: int = 4500
const BEACON_INTERVAL_SEC: float = 0.85

var _udp_host: PacketPeerUDP = null
var _udp_client: PacketPeerUDP = null
var _advertising: bool = false
var _scanning: bool = false
var _beacon_payload: Dictionary = {}
var _beacon_timer: float = 0.0
var _discovered: Dictionary = {} # key "ip:port" -> Dictionary
var _pending_probes: Dictionary = {} # probe_id -> sent_msec

func start_advertising(meta: Dictionary) -> void:
	stop_advertising()
	_beacon_payload = meta.duplicate(true)
	_udp_host = PacketPeerUDP.new()
	_udp_host.set_broadcast_enabled(true)
	# Listen on discovery port so we can also answer direct PROBE queries immediately
	var err := _udp_host.bind(DISCOVERY_PORT)
	if err != OK:
		# Fallback ephemeral port if another local instance already bound 45910 (e.g. dual-process test)
		_udp_host.bind(0)
	_advertising = true
	_beacon_timer = 0.0
	if AppState:
		AppState.acquire_multicast_lock(true)
	_send_beacon_now()

func update_advertised_meta(meta: Dictionary) -> void:
	_beacon_payload = meta.duplicate(true)
	if _advertising:
		_send_beacon_now()

func stop_advertising() -> void:
	_advertising = false
	if _udp_host != null:
		_udp_host.close()
		_udp_host = null
	if not _scanning and AppState:
		AppState.acquire_multicast_lock(false)

func start_scanning() -> void:
	stop_scanning()
	_discovered.clear()
	_udp_client = PacketPeerUDP.new()
	_udp_client.set_broadcast_enabled(true)
	var err := _udp_client.bind(DISCOVERY_PORT)
	if err != OK:
		# Ephemeral port still receives direct PROBE_REPLY responses from hosts on 45910
		_udp_client.bind(0)
	_scanning = true
	if AppState:
		AppState.acquire_multicast_lock(true)
	send_discovery_probe()

func stop_scanning() -> void:
	_scanning = false
	if _udp_client != null:
		_udp_client.close()
		_udp_client = null
	if not _advertising and AppState:
		AppState.acquire_multicast_lock(false)

func send_discovery_probe() -> void:
	if _udp_client == null:
		return
	var probe_id := str(Time.get_ticks_msec()) + "_" + str(randi() % 9999)
	_pending_probes[probe_id] = Time.get_ticks_msec()
	var msg := JSON.stringify({"type": "NEXUS_PROBE", "probe_id": probe_id, "proto": AppState.PROTOCOL_VERSION if AppState else 1}).to_utf8_buffer()
	for target in _get_broadcast_targets():
		_udp_client.set_dest_address(target, DISCOVERY_PORT)
		_udp_client.put_packet(msg)

func get_rooms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in _discovered.keys():
		out.append(_discovered[k])
	out.sort_custom(func(a, b): return int(a.get("latency_ms", 999)) < int(b.get("latency_ms", 999)))
	return out

func find_room_by_code(code: String) -> Dictionary:
	var clean := code.strip_edges().to_upper()
	for r in _discovered.values():
		if str(r.get("room_code", "")).to_upper() == clean:
			return r
	return {}

func _process(delta: float) -> void:
	var now_ms := Time.get_ticks_msec()
	if _advertising and _udp_host != null:
		_beacon_timer += delta
		if _beacon_timer >= BEACON_INTERVAL_SEC:
			_beacon_timer = 0.0
			_send_beacon_now()
		while _udp_host.get_available_packet_count() > 0:
			var pkt := _udp_host.get_packet()
			var rip := _udp_host.get_packet_ip()
			var rport := _udp_host.get_packet_port()
			var parsed := _parse_packet(pkt)
			if parsed.get("type", "") == "NEXUS_PROBE":
				var reply := _beacon_payload.duplicate(true)
				reply["type"] = "NEXUS_BEACON"
				reply["probe_id"] = str(parsed.get("probe_id", ""))
				_udp_host.set_dest_address(rip, rport)
				_udp_host.put_packet(JSON.stringify(reply).to_utf8_buffer())

	if _scanning and _udp_client != null:
		var dirty := false
		while _udp_client.get_available_packet_count() > 0:
			var pkt := _udp_client.get_packet()
			var rip := _udp_client.get_packet_ip()
			var parsed := _parse_packet(pkt)
			if parsed.get("type", "") != "NEXUS_BEACON":
				continue
			var ip := str(parsed.get("ip", ""))
			if ip.is_empty() or ip == "0.0.0.0":
				ip = rip
			var port := int(parsed.get("port", 45900))
			var key := "%s:%d" % [ip, port]
			var rtt := int(_discovered.get(key, {}).get("latency_ms", 12))
			var pid := str(parsed.get("probe_id", ""))
			if not pid.is_empty() and _pending_probes.has(pid):
				rtt = maxi(1, now_ms - int(_pending_probes[pid]))
			parsed["ip"] = ip
			parsed["latency_ms"] = rtt
			parsed["last_seen_ms"] = now_ms
			_discovered[key] = parsed
			dirty = true

		# Prune expired rooms
		var to_remove: Array[String] = []
		for k in _discovered.keys():
			if now_ms - int(_discovered[k].get("last_seen_ms", 0)) > ROOM_STALE_MS:
				to_remove.append(str(k))
		for k in to_remove:
			_discovered.erase(k)
			dirty = true

		if dirty:
			rooms_updated.emit(get_rooms())

func _send_beacon_now() -> void:
	if _udp_host == null or _beacon_payload.is_empty():
		return
	var payload := _beacon_payload.duplicate(true)
	payload["type"] = "NEXUS_BEACON"
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	for target in _get_broadcast_targets():
		_udp_host.set_dest_address(target, DISCOVERY_PORT)
		_udp_host.put_packet(bytes)

func _get_broadcast_targets() -> Array[String]:
	var targets: Array[String] = ["255.255.255.255", "127.0.0.1"]
	for addr in IP.get_local_addresses():
		if addr.find(":") != -1 or addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		var parts := addr.split(".")
		if parts.size() == 4:
			var sub := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			if not targets.has(sub):
				targets.append(sub)
	return targets

func _parse_packet(pkt: PackedByteArray) -> Dictionary:
	var txt := pkt.get_string_from_utf8()
	var json := JSON.new()
	if json.parse(txt) != OK:
		return {}
	var data: Variant = json.get_data()
	return data if data is Dictionary else {}
