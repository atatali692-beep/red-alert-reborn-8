class_name WorldMapV2
extends RefCounted
## Stage 12 binary/zlib-compressed WorldMap v2 serializer & inspector.
## Packs terrain, elevation (0-5), water depth (0-3), ore/gem type+amount, and flags
## into a compact compressed byte blob suitable for 128x128 - 256x256 mobile maps.

const FORMAT_VERSION: int = 2
const MAGIC: String = "RARMAPV2"
const HEADER_SIZE: int = 16


static func pack_layers(
	width: int,
	height: int,
	terrain: PackedInt32Array,
	elevation: PackedInt32Array,
	ore_amount: PackedInt32Array,
	ore_type: PackedByteArray,
	water_depth: PackedByteArray,
	cell_flags: PackedByteArray
) -> PackedByteArray:
	var total: int = width * height
	var raw := PackedByteArray()
	# Per cell: terrain(1) + elev(1) + ore_type(1) + water_depth(1) + flags(1) + ore_amt(2) = 7 bytes
	raw.resize(total * 7)
	for i in range(total):
		var off: int = i * 7
		raw[off] = clampi(int(terrain[i]), 0, 255)
		raw[off + 1] = clampi(int(elevation[i]), 0, 5)
		raw[off + 2] = clampi(int(ore_type[i]) if i < ore_type.size() else 0, 0, 255)
		raw[off + 3] = clampi(int(water_depth[i]) if i < water_depth.size() else 0, 0, 3)
		raw[off + 4] = clampi(int(cell_flags[i]) if i < cell_flags.size() else 0, 0, 255)
		var amt: int = clampi(int(ore_amount[i]), 0, 65535)
		raw[off + 5] = amt & 0xFF
		raw[off + 6] = (amt >> 8) & 0xFF

	var compressed: PackedByteArray = raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var header := PackedByteArray()
	header.resize(HEADER_SIZE)
	var magic_bytes: PackedByteArray = MAGIC.to_ascii_buffer()
	for m in range(8):
		header[m] = magic_bytes[m]
	header.encode_u16(8, FORMAT_VERSION)
	header.encode_u16(10, clampi(width, 1, 65535))
	header.encode_u16(12, clampi(height, 1, 65535))
	header.encode_u16(14, raw.size() & 0xFFFF)

	var out := PackedByteArray()
	out.append_array(header)
	out.append_array(compressed)
	return out


static func unpack_layers(blob: PackedByteArray) -> Dictionary:
	if blob.size() <= HEADER_SIZE:
		return {}
	var magic_str: String = blob.slice(0, 8).get_string_from_ascii()
	if magic_str != MAGIC:
		return {}
	var ver: int = blob.decode_u16(8)
	if ver != FORMAT_VERSION:
		return {}
	var w: int = blob.decode_u16(10)
	var h: int = blob.decode_u16(12)
	var total: int = w * h
	var expected_bytes: int = total * 7
	var comp: PackedByteArray = blob.slice(HEADER_SIZE)
	var raw: PackedByteArray = comp.decompress(expected_bytes, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != expected_bytes:
		return {}

	var terrain := PackedInt32Array()
	var elevation := PackedInt32Array()
	var ore_amount := PackedInt32Array()
	var ore_type := PackedByteArray()
	var water_depth := PackedByteArray()
	var cell_flags := PackedByteArray()
	terrain.resize(total)
	elevation.resize(total)
	ore_amount.resize(total)
	ore_type.resize(total)
	water_depth.resize(total)
	cell_flags.resize(total)

	for i in range(total):
		var off: int = i * 7
		terrain[i] = int(raw[off])
		elevation[i] = int(raw[off + 1])
		ore_type[i] = int(raw[off + 2])
		water_depth[i] = int(raw[off + 3])
		cell_flags[i] = int(raw[off + 4])
		ore_amount[i] = int(raw[off + 5]) | (int(raw[off + 6]) << 8)

	return {
		"version": ver,
		"width": w,
		"height": h,
		"terrain": terrain,
		"elevation": elevation,
		"ore_amount": ore_amount,
		"ore_type": ore_type,
		"water_depth": water_depth,
		"cell_flags": cell_flags,
		"compressed_bytes": blob.size(),
		"raw_bytes": expected_bytes,
	}


static func compute_summary(
	width: int,
	height: int,
	biome: String,
	terrain: PackedInt32Array,
	ore_type: PackedByteArray,
	water_depth: PackedByteArray
) -> Dictionary:
	var total: int = maxi(1, width * height)
	var water_cells: int = 0
	var deep_water: int = 0
	var ore_gold: int = 0
	var ore_gems: int = 0
	for i in range(terrain.size()):
		if int(terrain[i]) == WorldManager.TerrainType.WATER:
			water_cells += 1
			if i < water_depth.size() and int(water_depth[i]) >= 2:
				deep_water += 1
		if i < ore_type.size():
			if int(ore_type[i]) == WorldManager.ORE_GOLD:
				ore_gold += 1
			elif int(ore_type[i]) == WorldManager.ORE_GEMS:
				ore_gems += 1
	return {
		"format_version": FORMAT_VERSION,
		"width": width,
		"height": height,
		"biome": biome,
		"water_ratio": float(water_cells) / float(total),
		"deep_water_cells": deep_water,
		"gold_ore_cells": ore_gold,
		"gem_cells": ore_gems,
	}
