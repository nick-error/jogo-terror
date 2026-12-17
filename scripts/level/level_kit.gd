class_name LevelKit
extends NavigationRegion3D
## Ferramentas de construção de cenário por código (caixas, paredes com portas,
## telhados, lâmpadas). Usado pelo sítio e pelos cativeiros.

var _bulbs: Array[OmniLight3D] = []


func _process(_delta: float) -> void:
	# Lâmpadas piscando de vez em quando.
	for b in _bulbs:
		var base: float = b.get_meta("base")
		b.light_energy = base * (0.15 if randf() < 0.03 else 1.0)


# --- primitivas ------------------------------------------------------------------

## Caixa com mesh e (opcional) colisão. `layer` 1 = mundo, 4 = só bloqueia visão.
func box(center: Vector3, size: Vector3, kind: String, collide := true, layer := 1,
		tint := Color.WHITE, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	# Faces grandes divididas em pedaços de ~1,5 m: menos distorção de textura e de
	# vértice (efeito PS1) em paredes e pisos grandes.
	bm.subdivide_width = mini(int(size.x / 1.5), 10)
	bm.subdivide_height = mini(int(size.y / 1.5), 10)
	bm.subdivide_depth = mini(int(size.z / 1.5), 10)
	mi.mesh = bm
	# BoxMesh coloca as 6 faces num atlas 3x2 de UV; estes fatores dão ~1 repetição a cada 2 m.
	mi.material_override = Tex.mat(kind, Vector2(maxf(size.x, size.z) * 1.5, maxf(size.y, minf(size.x, size.z))), tint)
	parent.add_child(mi)
	mi.position = center
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = layer
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


## Parede ao longo de X (de x0 a x1, na linha z). `holes` = [[centro_x, largura, base, topo], ...]
func wall_x(z: float, x0: float, x1: float, h: float, kind: String, holes := [], t := 0.2, parent: Node3D = self) -> void:
	_wall(Vector3.RIGHT, Vector3(x0, 0, z), x1 - x0, h, kind, holes, t, parent)


## Parede ao longo de Z (de z0 a z1, na linha x).
func wall_z(x: float, z0: float, z1: float, h: float, kind: String, holes := [], t := 0.2, parent: Node3D = self) -> void:
	_wall(Vector3.BACK, Vector3(x, 0, z0), z1 - z0, h, kind, holes, t, parent)


func _wall(axis: Vector3, start: Vector3, length: float, h: float, kind: String, holes: Array, t: float, parent: Node3D) -> void:
	# Divide a parede em pedaços sólidos entre os buracos (portas/janelas),
	# e adiciona o pedaço de cima (verga) e de baixo (peitoril) de cada buraco.
	var across := Vector3(axis.z, 0, axis.x)  # eixo da espessura
	var sorted := holes.duplicate()
	sorted.sort_custom(func(a, b): return a[0] < b[0])
	var cursor := 0.0
	var origin_along := start.dot(axis)
	for hole in sorted:
		var c: float = hole[0] - origin_along
		var w: float = hole[1]
		var lo: float = hole[2]
		var hi: float = hole[3]
		_seg(axis, across, start, cursor, c - w / 2.0, 0.0, h, kind, t, parent)
		if lo > 0.0:
			_seg(axis, across, start, c - w / 2.0, c + w / 2.0, 0.0, lo, kind, t, parent)
		if hi < h:
			_seg(axis, across, start, c - w / 2.0, c + w / 2.0, hi, h, kind, t, parent)
		cursor = c + w / 2.0
	_seg(axis, across, start, cursor, length, 0.0, h, kind, t, parent)


func _seg(axis: Vector3, across: Vector3, start: Vector3, a: float, b: float, y0: float, y1: float,
		kind: String, t: float, parent: Node3D) -> void:
	if b - a < 0.01 or y1 - y0 < 0.01:
		return
	var center := start + axis * ((a + b) / 2.0) + Vector3(0, (y0 + y1) / 2.0, 0)
	var size := axis.abs() * (b - a) + across.abs() * t + Vector3(0, y1 - y0, 0)
	box(center, size, kind, true, 1, Color.WHITE, parent)


func roof(center: Vector3, w: float, d: float, h: float, kind := "telha") -> void:
	# Telhado de duas águas: PrismMesh (triângulo em XY, estendido em Z).
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(w, h, d)
	mi.mesh = pm
	mi.material_override = Tex.mat(kind, Vector2(w, d) * 0.5)
	add_child(mi)
	mi.position = center + Vector3(0, h / 2.0, 0)


func bulb(pos: Vector3, energy := 0.9, color := Color(1.0, 0.75, 0.45), range_m := 7.0, parent: Node3D = self) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.set_meta("base", energy)
	parent.add_child(l)
	l.position = pos
	box(pos + Vector3(0, 0.1, 0), Vector3(0.08, 0.12, 0.08), "liso", false, 1, Color(1, 0.9, 0.6), parent) \
		.material_override = Tex.mat("liso", Vector2.ONE, Color(1, 0.85, 0.5), 3.0)
	_bulbs.append(l)
	return l


func cylinder(center: Vector3, radius: float, h: float, kind: String, collide := true, sides := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = h
	cm.radial_segments = sides  # poucos lados = cara de PS1
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = Tex.mat(kind, Vector2(radius * 4.0, h * 0.5))
	add_child(mi)
	mi.position = center
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = h
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)
	return mi
