extends Node
## The big puddles in the car park (it's been flooded all week). They're drawn by the ground
## shader (wet_ground.gdshader: `spots`); this keeps track of who walks or drives through them
## and sends the shader a ring of ripples for each step or tyre, with a splash you can hear.
##
## Anything in the group "splashers" stirs them: the guards (you, when you're outside, and the
## others in co-op), the police on his walk-round, and cars coming and going.

## x, z, radius (metres).
const SPOTS := [
	Vector3(2.9, 0.4, 1.05),      # by the booth's corner, the first one you meet going out
	Vector3(-4.6, -14.2, 1.7),    # the aisle under the lamp (it shines in it)
	Vector3(6.2, -18.5, 1.3),
	Vector3(-5.5, -31.0, 2.1),    # towards Row C
	Vector3(13.2, -35.0, 1.4),    # on the way to the old hut
	Vector3(11.5, -6.5, 1.2),     # towards the Nite Stop
	Vector3(-12.8, -25.0, 1.3),
]
const STEP := 0.65                ## metres between splashes when walking through
const MAX := 16

var ambience: Node
var materials: Array = []         ## ShaderMaterials using wet_ground.gdshader
var _splashes: Array = []         ## Vector4(x, z, start, strength), newest last
var _last := {}                   ## node instance id -> where it last splashed (Vector2)
var _now := 0.0
var _scan_t := 0.0
var _who: Array = []


func add_material(m: ShaderMaterial) -> void:
	materials.append(m)
	var arr := PackedVector4Array()
	for s in SPOTS:
		arr.append(Vector4(s.x, s.y, s.z, 1.0))
	while arr.size() < 8:
		arr.append(Vector4.ZERO)
	m.set_shader_parameter("spots", arr)
	_push()


## Which puddle (index) a point is in, or -1.
static func puddle_at(x: float, z: float) -> int:
	for i in SPOTS.size():
		var s: Vector3 = SPOTS[i]
		if Vector2(x - s.x, z - s.y).length() < s.z * 0.85:
			return i
	return -1


## A ring of ripples (and a splash sound) at a point, if it's in a puddle.
func splash(pos: Vector3, strength := 1.0, sound := true) -> bool:
	if puddle_at(pos.x, pos.z) < 0:
		return false
	_splashes.append(Vector4(pos.x, pos.z, _now, strength))
	while _splashes.size() > MAX:
		_splashes.pop_front()
	_push()
	if sound and ambience:
		var n := "puddle_car" if strength > 1.4 else "puddle_step"
		ambience.play_at(n, Vector3(pos.x, -0.1, pos.z), -4.0 if strength > 1.4 else -8.0, "Outside", 3.0)
	return true


func _push() -> void:
	var arr := PackedVector4Array()
	for s in _splashes:
		arr.append(s)
	while arr.size() < MAX:
		arr.append(Vector4(0, 0, -100.0, 0.0))
	for m in materials:
		m.set_shader_parameter("splashes", arr)


func _process(delta: float) -> void:
	_now += delta
	for m in materials:
		m.set_shader_parameter("now", _now)
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.5
		_who = get_tree().get_nodes_in_group("splashers")
	for n in _who:
		if not is_instance_valid(n) or not (n is Node3D) or not n.is_inside_tree() or not n.is_visible_in_tree():
			continue
		# The player's camera only counts when they're out in the car park.
		if n is Camera3D and not bool(n.get("outside")):
			continue
		var p: Vector3 = (n as Node3D).global_position
		var id: int = n.get_instance_id()
		var here := Vector2(p.x, p.z)
		if puddle_at(p.x, p.z) < 0:
			_last.erase(id)
			continue
		var car: bool = n.is_in_group("splash_car")
		if not _last.has(id) or (_last[id] as Vector2).distance_to(here) > (STEP * 1.6 if car else STEP):
			_last[id] = here
			splash(p, 1.8 if car else 1.0)
