extends RefCounted
## One walk cycle for everyone built by person_model.gd / player_model.gd (visitors, the police, the
## co-op guards, people on the pavements). `phase` goes up 2*PI a stride; `amount` 0..1 eases it in
## and out so starting and stopping don't snap.
##
##   Gait.walk(person, phase, amount) -> float   # returns the hip drop (<= 0) to add to the body's height
##
## Legs swing from the hip and the knee folds as the foot comes through; the arms swing against the
## legs, elbows a little bent; the shoulders roll very slightly with each step.

const STRIDE := 0.46        ## hip swing (radians)
const KNEE := 0.85          ## knee fold as the leg swings forward
const ARM := 0.34           ## shoulder swing


static func walk(p: Node3D, phase: float, amount := 1.0) -> float:
	var s := sin(phase)
	var c := cos(phase)
	_rot(p, "LegL", s * STRIDE * amount)
	_rot(p, "LegR", -s * STRIDE * amount)
	# A leg is coming forward when its swing angle is falling: fold that knee (and a little always).
	_rot(p, "LegL/KneeL", (0.06 + maxf(0.0, -c) * KNEE * (0.4 + 0.6 * maxf(0.0, s + 0.3))) * amount)
	_rot(p, "LegR/KneeR", (0.06 + maxf(0.0, c) * KNEE * (0.4 + 0.6 * maxf(0.0, -s + 0.3))) * amount)
	# Arms against the legs. Someone holding a torch out keeps that arm steadier.
	var torch := p.get_node_or_null("Torch") as Node3D
	var la := 0.25 if torch and torch.visible else 1.0
	_rot(p, "ArmL", -s * ARM * amount * la)
	_rot(p, "ArmR", s * ARM * amount)
	_rot(p, "ArmL/Elbow", -(0.18 + maxf(0.0, -s) * 0.25) * amount)
	_rot(p, "ArmR/Elbow", -(0.18 + maxf(0.0, s) * 0.25) * amount)
	# Legs spread at full stride, so the hips sit lower; over the planted foot they're highest.
	return -absf(s) * 0.065 * amount


## Back to standing (arms relaxed, a soft bend at the elbow).
static func stand(p: Node3D) -> void:
	for n in ["LegL", "LegR", "LegL/KneeL", "LegR/KneeR", "ArmL", "ArmR"]:
		_rot(p, n, 0.0)
	_rot(p, "ArmL/Elbow", -0.12)
	_rot(p, "ArmR/Elbow", -0.12)


static func _rot(p: Node3D, path: String, x: float) -> void:
	var n := p.get_node_or_null(path) as Node3D
	if n:
		n.rotation.x = x
