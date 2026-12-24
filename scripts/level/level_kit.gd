class_name LevelKit
extends NavigationRegion3D
## Ferramentas de construção de cenário por código (caixas, paredes com portas,
## telhados, lâmpadas). Usado pelo sítio e pelos cativeiros.

var _bulbs: Array[OmniLight3D] = []


func _process(delta: float) -> void:
	# Lâmpadas: acesas quase sempre; de vez em quando (8-25 s) uma "piscada" curta de mau
	# contato, com um estalinho elétrico baixo. Antes piscavam várias vezes por segundo.
	for b in _bulbs:
		var base: float = b.get_meta("base")
		var t: float = b.get_meta("next", randf_range(3.0, 20.0)) - delta
		var burst: float = b.get_meta("burst", 0.0)
		if t <= 0.0:
			t = randf_range(8.0, 25.0)
			burst = randf_range(0.25, 0.6)
			if b.is_inside_tree() and base > 0.0 and b.get_meta("sound", true):
				Sfx.play_at("lampada", b.global_position, -12.0, 12.0)
		b.set_meta("next", t)
		if burst > 0.0:
			burst -= delta
			b.light_energy = base * (0.1 if fmod(burst, 0.12) < 0.06 else 0.8)
		else:
			b.light_energy = base
		b.set_meta("burst", burst)


# --- primitivas ------------------------------------------------------------------

## Caixa com mesh e (opcional) colisão. `layer` 1 = mundo, 4 = só bloqueia visão.
func box(center: Vector3, size: Vector3, kind: String, collide := true, layer := 1,
		tint := Color.WHITE, parent: Node3D = self) -> MeshInstance3D:
	return _box(center, size, kind, collide, layer, tint, parent, Vector2.ZERO)


## Texturas pintadas para uma parede inteira (barra embaixo, umidade em cima...).
const WALL_KINDS := ["reboco_sujo", "papel_parede", "azulejo", "parede"]


func _box(center: Vector3, size: Vector3, kind: String, collide: bool, layer: int, tint: Color,
		parent: Node3D, wall: Vector2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var skip := -1
	if kind in WALL_KINDS and wall == Vector2.ZERO:
		if size.y >= 1.8:
			wall = Vector2(0.0, size.y)
		elif kind == "azulejo":
			kind = "ladrilho"      # azulejo deitado = piso de ladrilho hidráulico
		elif kind != "parede":
			kind = "reboco_liso"   # mureta, laje, remendo: sem a barra pintada
	var boards := maxf(size.x, maxf(size.y, size.z))
	var mid := size.x + size.y + size.z - boards - minf(size.x, minf(size.y, size.z))
	if boards < 2.3 or mid < 0.35:
		# Móvel ou ripa: madeira inteira, sem os vãos entre tábuas de um assoalho/cerca.
		kind = {"madeira": "madeira_lisa", "tabua_escura": "tabua_lisa"}.get(kind, kind)
	if size.y <= 0.26 and size.x > 1.2 and size.z > 1.2 and center.y > 1.5 and kind in ["piso_sujo", "ladrilho", "tabua_escura", "reboco_liso"]:
		# Laje: em cima é o piso de um cômodo, embaixo é o forro de tábuas do outro.
		skip = 5
		var under := MeshInstance3D.new()
		under.mesh = Loft.box_mesh(size, "forro", Vector2.ZERO, false, 5)
		under.material_override = Tex.mat("forro", Vector2.ONE, tint)
		mi.add_child(under)
	mi.mesh = Loft.box_mesh(size, kind, wall, false, -1, skip)
	mi.material_override = Tex.mat(kind, Vector2.ONE, tint)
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
		_seg(axis, across, start, cursor, c - w / 2.0, 0.0, h, kind, t, parent, h)
		if lo > 0.0:
			_seg(axis, across, start, c - w / 2.0, c + w / 2.0, 0.0, lo, kind, t, parent, h)
		if hi < h:
			_seg(axis, across, start, c - w / 2.0, c + w / 2.0, hi, h, kind, t, parent, h)
		cursor = c + w / 2.0
	_seg(axis, across, start, cursor, length, 0.0, h, kind, t, parent, h)


func _seg(axis: Vector3, across: Vector3, start: Vector3, a: float, b: float, y0: float, y1: float,
		kind: String, t: float, parent: Node3D, h: float) -> void:
	if b - a < 0.01 or y1 - y0 < 0.01:
		return
	var center := start + axis * ((a + b) / 2.0) + Vector3(0, (y0 + y1) / 2.0, 0)
	var size := axis.abs() * (b - a) + across.abs() * t + Vector3(0, y1 - y0, 0)
	_box(center, size, kind, true, 1, Color.WHITE, parent, Vector2(y0, h) if kind in WALL_KINDS else Vector2.ZERO)


## Mancha colada numa superfície: sangue, sujeira, rastro, mão, teia (texturas DECALS).
## `normal` = para onde a superfície olha; `yaw` gira a mancha no próprio plano.
func decal(center: Vector3, size: Vector2, kind: String, normal := Vector3.UP, yaw := 0.0,
		tint := Color.WHITE, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = Tex.mat(kind, Vector2(1, maxf(1.0, roundf(size.y / size.x)) if kind == "arrasto" else 1.0), tint)
	parent.add_child(mi)
	var up := Vector3.FORWARD if absf(normal.y) > 0.9 else Vector3.UP
	mi.basis = Basis.looking_at(-normal, up) * Basis(Vector3.BACK, yaw)
	mi.position = center + normal * 0.004
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func roof(center: Vector3, w: float, d: float, h: float, kind := "telha") -> void:
	# Telhado de duas águas: as duas faces inclinadas com a telha em escala real (fileiras
	# descendo a água), empenas de reboco e uma cumeeira.
	var hw := w / 2.0
	var slope := Vector2(hw, h).length()
	var ang := atan2(h, hw)
	for sx in [-1.0, 1.0]:
		var n := Node3D.new()
		add_child(n)
		n.position = center + Vector3(sx * hw / 2.0, h / 2.0, 0)
		n.rotation.z = -sx * ang
		var mi := MeshInstance3D.new()
		var m := Loft.box_mesh(Vector3(d, 0.1, slope), kind)
		mi.mesh = m
		mi.material_override = Tex.mat(kind)
		mi.rotation.y = sx * PI / 2.0
		n.add_child(mi)
	for sz in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3(0, 0, sz))
		var pts := [Vector3(-hw + 0.5, 0, 0), Vector3(0, h - 0.5 * h / hw, 0), Vector3(hw - 0.5, 0, 0)]
		if sz < 0.0:
			pts.reverse()
		for p in pts:
			st.set_uv(Vector2(p.x, -p.y) / 2.0)
			st.add_vertex(p)
		var gable := MeshInstance3D.new()
		gable.mesh = st.commit()
		gable.material_override = Tex.mat("reboco_liso")
		add_child(gable)
		gable.position = center + Vector3(0, 0, sz * (d / 2.0 - 0.7))
	box(center + Vector3(0, h + 0.06, 0), Vector3(0.3, 0.12, d), kind, false)


## Só a luz, sem lâmpada visível (brasa da fornalha, chama de vela...).
func glow_light(pos: Vector3, energy: float, color: Color, range_m: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.set_meta("base", energy)
	add_child(l)
	l.global_position = pos
	return l


func bulb(pos: Vector3, energy := 0.9, color := Color(1.0, 0.75, 0.45), range_m := 7.0, parent: Node3D = self) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.set_meta("base", energy)
	parent.add_child(l)
	l.position = pos
	# Bocal escuro + bulbo de vidro redondo (antes era uma caixinha branca estourada).
	var sock := CylinderMesh.new()
	sock.top_radius = 0.025
	sock.bottom_radius = 0.03
	sock.height = 0.07
	sock.radial_segments = 8
	sock.rings = 1
	var smi := MeshInstance3D.new()
	smi.mesh = sock
	smi.material_override = Tex.mat("metal", Vector2.ONE, Color(0.15, 0.13, 0.1))
	parent.add_child(smi)
	smi.position = pos + Vector3(0, 0.2, 0)
	var glass := SphereMesh.new()
	glass.radius = 0.055
	glass.height = 0.12
	glass.radial_segments = 10
	glass.rings = 5
	var gmi := MeshInstance3D.new()
	gmi.mesh = glass
	gmi.material_override = Tex.mat("liso", Vector2.ONE, Color(1.0, 0.82, 0.55), 1.6)
	parent.add_child(gmi)
	gmi.position = pos + Vector3(0, 0.12, 0)
	l.set_meta("glass", gmi)  # quadro de luz desligado: o vidro apaga junto
	_bulbs.append(l)
	return l


## Lâmpada pendurada no fio: fio até o teto (`drop` m), bocal escuro e o bulbo de vidro
## (esfera + pescoço) brilhando quente. No lugar da caixinha branca de antes.
func hanging_bulb(pos: Vector3, energy := 0.6, drop := 0.4, color := Color(1.0, 0.72, 0.42), range_m := 6.5) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.set_meta("base", energy)
	add_child(l)
	l.position = pos + Vector3(0, -0.12, 0)
	_bulbs.append(l)
	var n := Node3D.new()
	add_child(n)
	n.position = pos
	var cord := CylinderMesh.new()
	cord.top_radius = 0.006
	cord.bottom_radius = 0.006
	cord.height = drop
	cord.radial_segments = 4
	cord.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cord
	mi.material_override = Tex.mat("liso", Vector2.ONE, Color(0.05, 0.05, 0.05))
	mi.position.y = drop / 2.0
	n.add_child(mi)
	var sock := CylinderMesh.new()
	sock.top_radius = 0.022
	sock.bottom_radius = 0.026
	sock.height = 0.06
	sock.radial_segments = 8
	sock.rings = 1
	var smi := MeshInstance3D.new()
	smi.mesh = sock
	smi.material_override = Tex.mat("metal", Vector2.ONE, Color(0.15, 0.13, 0.1))
	smi.position.y = -0.03
	n.add_child(smi)
	var glass := SphereMesh.new()
	glass.radius = 0.045
	glass.height = 0.1
	glass.radial_segments = 10
	glass.rings = 5
	var gmi := MeshInstance3D.new()
	gmi.mesh = glass
	gmi.material_override = Tex.mat("liso", Vector2.ONE, Color(1.0, 0.82, 0.55), 1.6)
	gmi.position.y = -0.1
	n.add_child(gmi)
	l.set_meta("glass", gmi)
	return l


## Copa de árvore: 3 cartões cruzados com a galhada recortada (textura "copa"). Origem na base
## da copa, 1 m de altura; normais para cima, para a luz bater igual em todos os lados.
static var _tree: ArrayMesh

static func tree_mesh() -> ArrayMesh:
	return _cards("copa", 3)


static func _cards(_kind: String, count: int) -> ArrayMesh:
	if _tree and count == 3:
		return _tree
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in count:
		var d := Vector3(cos(k * PI / count), 0, sin(k * PI / count)) * 0.5
		var pts := [[-d, Vector2(0, 1)], [-d + Vector3.UP, Vector2(0, 0)], [d + Vector3.UP, Vector2(1, 0)], [d, Vector2(1, 1)]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(pts[i][1])
			st.add_vertex(pts[i][0])
	var m := st.commit()
	if count == 3:
		_tree = m
	return m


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


# --- móveis e peças reaproveitadas (sítio, cativeiros, casarão) -------------------------

func _iron_mat(col := Color(0.28, 0.24, 0.21)) -> Material:
	return Tex.mat("metal", Vector2.ONE, col)


## Barra cilíndrica de `a` até `b` (pode ser em qualquer direção).
func _bar(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = (a + b) / 2.0
	var dir := (b - a).normalized()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		mi.basis = Basis(Quaternion(Vector3.UP, dir))
	return mi


func _solid(parent: Node3D, center: Vector3, size: Vector3) -> CollisionShape3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	sb.position = center
	return cs


## Baú de madeira oco, com a tampa entreaberta: deitado lá dentro, só se vê por uma fresta.
func _chest(parent: Node3D, at: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	n.rotation.y = yaw
	var wood := Color(0.36, 0.24, 0.14)
	var L := 1.5
	var W := 0.75
	var H := 0.65
	var t := 0.05
	box(Vector3(0, t / 2.0, 0), Vector3(L, t, W), "madeira", false, 1, wood, n)
	box(Vector3(0, H / 2.0, -W / 2.0), Vector3(L, H, t), "madeira", false, 1, wood, n)
	box(Vector3(0, H / 2.0, W / 2.0), Vector3(L, H, t), "madeira", false, 1, wood, n)
	box(Vector3(-L / 2.0, H / 2.0, 0), Vector3(t, H, W), "madeira", false, 1, wood, n)
	box(Vector3(L / 2.0, H / 2.0, 0), Vector3(t, H, W), "madeira", false, 1, wood, n)
	# Cantoneiras de ferro e a tampa (dobradiça atrás, aberta só um dedo).
	for x in [-L / 2.0, L / 2.0]:
		box(Vector3(x, H / 2.0, W / 2.0 + 0.03), Vector3(0.06, H, 0.01), "metal", false, 1, Color(0.2, 0.2, 0.2), n)
	var lid := Node3D.new()
	n.add_child(lid)
	lid.position = Vector3(0, H, -W / 2.0)
	lid.rotation.x = -0.07
	box(Vector3(0, 0.03, W / 2.0), Vector3(L + 0.04, 0.06, W + 0.04), "madeira", false, 1, wood.darkened(0.1), lid)
	_solid(n, Vector3(0, H / 2.0 + 0.03, 0), Vector3(L, H + 0.06, W))
	var inside := n.to_global(Vector3(0, 0.08, 0.05))
	var out := n.to_global(Vector3(0, 0.1, W / 2.0 + 0.7))
	var hs := HideSpot.make(n, n.to_global(Vector3(0, H / 2.0, W / 2.0 + 0.1)), Vector3(L, H, 0.3), inside, out, "Entrar no baú")
	hs.eye_height = 0.55   # deitado: olho na altura da fresta da tampa
	var f := n.global_basis.z  # frente do baú
	hs.look_yaw = atan2(-f.x, -f.z)  # olhando para fora, pela fresta


func _barrel(at: Vector3, parent: Node3D = self) -> void:
	var wood := Tex.mat("madeira", Vector2(2, 1), Color(0.5, 0.36, 0.22))
	var iron := _iron_mat(Color(0.2, 0.2, 0.2))
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	var bm := CylinderMesh.new()
	bm.top_radius = 0.3
	bm.bottom_radius = 0.3
	bm.height = 0.9
	bm.radial_segments = 10
	bm.rings = 2
	var body := MeshInstance3D.new()
	body.mesh = bm
	body.material_override = wood
	body.position.y = 0.45
	n.add_child(body)
	for y in [0.12, 0.45, 0.78]:
		var hm := CylinderMesh.new()
		hm.top_radius = 0.31
		hm.bottom_radius = 0.31
		hm.height = 0.04
		hm.radial_segments = 10
		var hoop := MeshInstance3D.new()
		hoop.mesh = hm
		hoop.material_override = iron
		hoop.position.y = y
		n.add_child(hoop)
	_solid(n, Vector3(0, 0.45, 0), Vector3(0.6, 0.9, 0.6))


## Guarda-roupa OCO (antes era uma caixa maciça: por dentro não se via nada, as faces
## internas não são desenhadas). Fundo, laterais, teto e duas portas com uma fresta no meio:
## lá dentro a visão é só por essa fresta. Frente virada para +X local (`yaw` gira).
func _wardrobe(at: Vector3, yaw := 0.0) -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = at
	n.rotation.y = yaw
	var D := 0.9   # profundidade (X)
	var W := 1.4   # largura (Z)
	var H := 2.1
	var t := 0.05
	var k := "tabua_escura"
	box(Vector3(-D / 2.0 + t / 2.0, H / 2.0, 0), Vector3(t, H, W), k, true, 1, Color.WHITE, n)       # fundo
	box(Vector3(0, H / 2.0, -W / 2.0 + t / 2.0), Vector3(D, H, t), k, true, 1, Color.WHITE, n)       # laterais
	box(Vector3(0, H / 2.0, W / 2.0 - t / 2.0), Vector3(D, H, t), k, true, 1, Color.WHITE, n)
	box(Vector3(0, H - t / 2.0, 0), Vector3(D, t, W), k, false, 1, Color.WHITE, n)                     # teto
	box(Vector3(0, t / 2.0, 0), Vector3(D, t, W), k, false, 1, Color.WHITE, n)                         # chão
	# Portas: cada uma cobre metade menos 1,5 cm (a fresta do meio).
	var half := W / 2.0 - 0.015
	for sgn in [-1.0, 1.0]:
		box(Vector3(D / 2.0 - t / 2.0, H / 2.0, sgn * (0.015 + half / 2.0)), Vector3(t, H - 0.04, half), k, true, 1, Color(0.85, 0.8, 0.75), n)
		box(Vector3(D / 2.0 + 0.01, 1.05, sgn * 0.08), Vector3(0.03, 0.12, 0.02), "metal", false, 1, Color(0.5, 0.45, 0.3), n)  # puxador
	# Cabides e um casaco velho lá dentro (para ter o que ver no escuro).
	box(Vector3(-0.1, 1.8, 0), Vector3(0.02, 0.02, W - 0.1), "metal", false, 1, Color(0.4, 0.4, 0.4), n)
	box(Vector3(-0.15, 1.35, -0.4), Vector3(0.12, 0.85, 0.45), "pano", false, 1, Color(0.25, 0.22, 0.3), n)
	var hs := HideSpot.make(n, n.to_global(Vector3(0.55, 1.0, 0)), Vector3(0.3, 1.8, 1.2),
		n.to_global(Vector3(-0.05, 0.1, 0)), n.to_global(Vector3(1.15, 0.1, 0)), "Entrar no guarda-roupa")
	hs.eye_height = 1.45
	var f := n.global_basis.x  # frente do guarda-roupa
	hs.look_yaw = atan2(-f.x, -f.z)  # olhando para fora, pela fresta
