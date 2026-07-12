extends Node

# Network diagnostics for the spawn-path investigation. Prints once/sec on server
# and client. The decisive question: does packet loss / RTT climb with ACTIVE
# SPAWNING (spawns/s > 0) — implicating the reliable per-item spawn RPC path — or
# with STANDING item count at rest — implicating the per-frame position sync
# (which is unchanged from before the migration)?
#
# Enable via main.gd (NET_DEBUG). Spawn some items, watch the numbers, then STOP
# spawning and watch whether loss/RTT subside while item count stays high.

const BYTES_PER_SPAWN := 88  # measured per-item cost in the batched compact op RPC

var _last_items := 0
var _accum := 0.0

func _process(delta: float) -> void:
	_accum += delta
	if _accum < 1.0: return
	_accum = 0.0

	var role := "server" if multiplayer.is_server() else "client"
	var items := NodeManager._entries.size()
	var spawns: int = maxi(items - _last_items, 0)
	_last_items = items

	print("[net %s] items=%d  spawns/s=%d  spawn_reliable=%.1f KB/s" % [
		role, items, spawns, spawns * BYTES_PER_SPAWN / 1024.0])

	var peer := multiplayer.multiplayer_peer
	if not (peer is ENetMultiplayerPeer): return
	var enet := peer as ENetMultiplayerPeer
	for id in multiplayer.get_peers():
		var pp := enet.get_peer(id)
		if not pp: continue
		# rtt and loss climb under congestion; throttle is ENet's send-rate limiter
		# (1.0 = full rate, lower = ENet is backing off because the link is saturated).
		var rtt := pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)
		var loss := pp.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / float(ENetPacketPeer.PACKET_LOSS_SCALE) * 100.0
		var throttle := pp.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE) / float(ENetPacketPeer.PACKET_THROTTLE_SCALE)
		print("        <-> peer %d: rtt=%.0fms  loss=%.2f%%  throttle=%.2f" % [
			id, rtt, loss, throttle])
