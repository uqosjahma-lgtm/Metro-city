extends Node3D
# car list + NPC traffic

# file, name, wheel radius, half track, front z, rear z, height
const LIST := [
	["jaecoo_j8", "JAECOO", 0.378, 0.82, 1.41, -1.41, 1.71],
	["bmw", "BMW M4", 0.35, 0.86, 1.54, -1.31, 1.45],
	["byd", "BYD SEAL", 0.35, 0.8, 1.52, -1.41, 1.45],
	["elantra", "ELANTRA", 0.33, 0.82, 1.43, -1.28, 1.43],
	["accent", "ACCENT", 0.31, 0.74, 1.35, -1.23, 1.46],
	["rover", "DISCOVERY", 0.39, 0.8, 1.54, -1.2, 1.89],
	["maybach", "MAYBACH", 0.38, 0.82, 1.84, -1.49, 1.51],
	["gclass", "G 900", 0.4, 0.98, 1.56, -1.32, 1.97]]

static var level := 1
const COUNTS := [5, 10, 16]
const NAMES := ["LOW", "MED", "HIGH"]
var player: Node3D
var npcs := []

static func eye(i: int) -> Vector3:
	if i == 0:
		return Vector3(0.378, 1.05, -0.08)
	return Vector3(0.37, -0.1 - LIST[i][2] + LIST[i][6] * 0.8, -0.15)

func setup(p: Node3D, count: int) -> void:
	player = p
	for i in count:
		var spec: Array = LIST[[1, 2, 5, 6, 3][i % 5]]  # lighter models
		var path := "res://%s_npc.glb" % spec[0]
		if not ResourceLoader.exists(path):
			continue
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.9, 1.2, 4.6)
		shape.shape = box
		shape.position.y = 0.75
		body.add_child(shape)
		body.add_child(load(path).instantiate())
		var road := -90.0 + 60.0 * (i % 4)
		var along_z := (i / 4) % 2 == 0
		var sign_dir := 1.0 if (i + i / 4) % 2 == 0 else -1.0
		var dir := Vector3(0, 0, sign_dir) if along_z else Vector3(sign_dir, 0, 0)
		var lane := Vector3(-dir.z, 0, dir.x) * 3.5  # right-hand traffic
		var across := Vector3(road, 0, 0) if along_z else Vector3(0, 0, road)
		body.position = across + lane + dir * (-140.0 + fmod(i * 53.0, 280.0))
		body.rotation.y = atan2(dir.x, dir.z)
		body.set_meta("dir", dir)
		add_child(body)
		npcs.append(body)

func _physics_process(delta: float) -> void:
	for i in npcs.size():
		var n: Node3D = npcs[i]
		var dir: Vector3 = n.get_meta("dir")
		var blocked := _ahead(n, dir, player.global_position)
		for j in npcs.size():  # cross traffic: only yield to lower numbers (no deadlock)
			var other: Vector3 = npcs[j].get_meta("dir")
			if j != i and (j < i or other == dir) and _ahead(n, dir, npcs[j].position):
				blocked = true
		if not blocked:
			n.position += dir * 9.0 * delta
		if n.position.dot(dir) > 165.0:
			n.position -= dir * 330.0
			n.reset_physics_interpolation()

func _ahead(n: Node3D, dir: Vector3, p: Vector3) -> bool:
	var d := p - n.position
	var f := d.dot(dir)
	return f > 0.0 and f < 10.0 and absf(d.dot(Vector3(-dir.z, 0, dir.x))) < 2.6
