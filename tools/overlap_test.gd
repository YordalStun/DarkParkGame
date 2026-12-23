extends SceneTree
## Finds surfaces that would flicker: two faces of different colours lying in exactly the same place,
## so the graphics card can't decide which to draw ("z-fighting", or clipping textures).
##
##   godot --headless --path . -s tools/overlap_test.gd -- --night=4
##
## It builds the real world, walks every flat face in it and compares the ones that share a plane and
## point the same way. A pair counts if they overlap by more than MIN_AREA and at least a few rays from
## the spot get out into the open (buried joints can't be seen, so they don't matter).

const GAP := 0.0008        ## metres apart that still counts as "the same place"
const MIN_AREA := 0.0015   ## square metres (a 4 cm square)
const RAYS := 20
const CELL := 1.0
## Shown a few at a time from far away, or drawn by a shader that keeps them apart.
const SKIP := ["glow_sprite", "rain_drop", "steam"]

var _tri := PackedVector3Array()      ## three points each
var _nrm := PackedVector3Array()
var _dst := PackedFloat32Array()
var _own := PackedInt32Array()
var _names: Array = []                ## [path, material key] per object
var _cells := {}                      ## for the rays: cell -> triangle ids


func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await create_timer(8.0).timeout
	var main := root.get_node("Main")
	_collect(main.world)
	var bad := _pairs()
	for line in bad:
		print("  FAIL  ", line)
	print("  %d faces in %d objects, %d flickering" % [_own.size(), _names.size(), bad.size()])
	print("RESULT: ", "PASS" if bad.is_empty() else "FAIL")
	quit(0 if bad.is_empty() else 1)


func _collect(world: Node) -> void:
	for n in world.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var path := str(world.get_path_to(mi))
		if path.contains("City/"):
			continue   # all of it is a street or more away
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			var key := _key(m)
			if key == "" or SKIP.any(func(w): return key.contains(w)):
				continue
			var arr := (mi.mesh as PrimitiveMesh).get_mesh_arrays() if mi.mesh is PrimitiveMesh else mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			var v: PackedVector3Array = mi.global_transform * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var idx = arr[Mesh.ARRAY_INDEX]
			var count: int = idx.size() if idx != null and idx.size() > 0 else v.size()
			var flip := -1.0 if mi.global_transform.basis.determinant() < 0.0 else 1.0
			_names.append([path, key])
			for i in range(0, count - 2, 3):
				var a := v[idx[i]] if idx != null and idx.size() > 0 else v[i]
				var b := v[idx[i + 1]] if idx != null and idx.size() > 0 else v[i + 1]
				var c := v[idx[i + 2]] if idx != null and idx.size() > 0 else v[i + 2]
				var cr := (c - a).cross(b - a) * flip   # Godot's front faces run clockwise
				if cr.length() < 2e-6:
					continue
				var id := _own.size()
				_tri.append_array([a, b, c])
				_nrm.append(cr.normalized())
				_dst.append(cr.normalized().dot(a))
				_own.append(_names.size() - 1)
				_bin(id, a, b, c)


func _key(m: Material) -> String:
	if m is ShaderMaterial and m.shader:
		return "shader %s %d" % [m.shader.resource_path.get_file(), m.get_instance_id()]
	if m is BaseMaterial3D:
		if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return ""
		return "%s %s" % [m.albedo_color.to_html(false), m.albedo_texture.resource_path.get_file() if m.albedo_texture else "plain"]
	return "none"


func _bin(id: int, a: Vector3, b: Vector3, c: Vector3) -> void:
	var lo := (a.min(b).min(c) / CELL).floor()
	var hi := (a.max(b).max(c) / CELL).floor()
	if (hi - lo).x * (hi - lo).z > 400.0:
		return   # the ground: rays only look upwards or sideways from it anyway
	for x in range(int(lo.x), int(hi.x) + 1):
		for y in range(int(lo.y), int(hi.y) + 1):
			for z in range(int(lo.z), int(hi.z) + 1):
				var k := Vector3i(x, y, z)
				if not _cells.has(k):
					_cells[k] = PackedInt32Array()
				_cells[k].append(id)


func _pairs() -> Array:
	# Faces grouped by direction, then sorted by how far along it they are.
	var by_dir := {}
	for i in _own.size():
		var k := Vector3i((_nrm[i] * 50.0).round())
		if not by_dir.has(k):
			by_dir[k] = []
		by_dir[k].append(i)
	var found := {}
	for k in by_dir:
		var ids: Array = by_dir[k]
		ids.sort_custom(func(p, q): return _dst[p] < _dst[q])
		for n in ids.size():
			var i: int = ids[n]
			for m in range(n + 1, ids.size()):
				var j: int = ids[m]
				if _dst[j] - _dst[i] > GAP:
					break
				if _own[i] == _own[j] or _names[_own[i]][1] == _names[_own[j]][1] or _nrm[i].dot(_nrm[j]) < 0.99999:
					continue
				var hit := _overlap(i, j)
				if hit[0] <= 0.0:
					continue
				var pk := Vector3i(mini(_own[i], _own[j]), maxi(_own[i], _own[j]), hash(k))
				if not found.has(pk):
					found[pk] = [0.0, 0.0, Vector3.ZERO, _nrm[i]]
				found[pk][0] += hit[0]
				if hit[0] > found[pk][1]:
					found[pk][1] = hit[0]
					found[pk][2] = hit[1]
	var out: Array = []
	for pk in found:
		var f: Array = found[pk]
		if f[3].y < -0.9 and f[2].y < 0.6:
			continue   # undersides of things standing on the ground
		if f[0] >= MIN_AREA and _open(f[2], f[3]) >= 4:
			out.append("%6.0f cm2 at %s: %s (%s) and %s (%s)" % [f[0] * 1e4, f[2].snapped(Vector3.ONE * 0.01),
				_names[pk.x][0], _names[pk.x][1], _names[pk.y][0], _names[pk.y][1]])
	return out


## [area, middle] of where two faces in the same plane overlap.
func _overlap(i: int, j: int) -> Array:
	var n := _nrm[i]
	var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := n.cross(u)
	var polys: Array = []
	for id in [i, j]:
		var p := PackedVector2Array()
		for q in 3:
			var v := _tri[id * 3 + q]
			p.append(Vector2(v.dot(u), v.dot(w)))
		polys.append(p)
	var area := 0.0
	var mid := Vector2.ZERO
	for part in Geometry2D.intersect_polygons(polys[0], polys[1]):
		var a := 0.0
		var c := Vector2.ZERO
		for q in part.size():
			a += part[q].cross(part[(q + 1) % part.size()]) * 0.5
			c += part[q]
		if absf(a) > area:
			mid = c / part.size()
		area += absf(a)
	return [area, u * mid.x + w * mid.y + n * _dst[i]]


## How many of RAYS from a spot get away. One that first meets the inside of something (a face seen from
## behind) is buried in it; one that meets the outside of something within 30 cm is in a crack.
func _open(p: Vector3, n: Vector3) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var free := 0
	var from := p + n * 0.0015
	for r in RAYS:
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		if d.dot(n) < 0.0:
			d = d.bounce(n)
		d = (d + n * 0.15).normalized()
		var best := INF
		var inside := false
		var seen := {}
		for step in 13:
			var cell := Vector3i(((from + d * step * 0.25) / CELL).floor())
			if seen.has(cell) or not _cells.has(cell):
				continue
			seen[cell] = true
			for id in _cells[cell]:
				var at = Geometry3D.segment_intersects_triangle(from, from + d * 3.0, _tri[id * 3], _tri[id * 3 + 1], _tri[id * 3 + 2])
				if at == null:
					continue
				var far := from.distance_to(at)
				if far > 1e-5 and far < best:
					best = far
					inside = _nrm[id].dot(d) > 0.0
		if not inside and best > 0.3:
			free += 1
	return free
