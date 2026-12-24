class_name Loft
## Malhas orgânicas low-poly: um "tubo" que passa por vários anéis de tamanhos diferentes.
## É como os modelos do PS1 eram feitos (perna, tronco, cabeça = poucos anéis de 6-10
## lados), em vez de empilhar caixas e esferas.

## `rings`: [[centro: Vector3, raio_x, raio_z, sombra(opcional 0..1)], ...] do começo ao fim.
## `uv`: repetições da textura (em volta, ao longo). `arc`/`arc0`: tubo aberto (cabelo, pano),
## em voltas; o meio da abertura fica na frente (-v) quando arc0 = automático.
## `folds` = pregas de pano: lado sim, lado não o raio encolhe, cada vez mais até a barra.
## `front`: em vez de enrolar, projeta a textura de frente (rostos), com (largura, base_y, altura).
static func tube(rings: Array, sides := 8, uv := Vector2.ONE, arc := 1.0, front := Vector3.ZERO,
		front_sign := -1.0, folds := 0.0) -> ArrayMesh:
	var n := rings.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var total := 0.0
	for i in range(1, n):
		total += (rings[i][0] as Vector3).distance_to(rings[i - 1][0])
	# O vão de um tubo aberto fica na frente (-Z) tanto subindo quanto descendo.
	var a0_ := PI / 2.0 if (rings[n - 1][0] as Vector3).y < (rings[0][0] as Vector3).y - 0.001 else -PI / 2.0
	var along := 0.0
	for i in n:
		var p: Vector3 = rings[i][0]
		var prev: Vector3 = rings[maxi(i - 1, 0)][0]
		var next: Vector3 = rings[mini(i + 1, n - 1)][0]
		var t := (next - prev).normalized()
		if t.length() < 0.5:
			t = Vector3.UP
		var ref := Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.BACK
		var u := (ref - t * ref.dot(t)).normalized()
		var v := u.cross(t)
		if i > 0:
			along += p.distance_to(prev)
		var shade: float = rings[i][3] if rings[i].size() > 3 else 1.0
		for k in sides + 1:
			var f := (1.0 - arc) / 2.0 + arc * float(k) / sides
			var a := a0_ + TAU * f
			var rx: float = rings[i][1]
			var rz: float = rings[i][2]
			if folds > 0.0:
				var fd := 1.0 - folds * (float(i) / (n - 1)) * (1.0 if k % 2 == 0 else -0.35) * (1.0 + 0.6 * sin(k * 2.3))
				rx *= fd
				rz *= fd
			var off := u * cos(a) * rx + v * sin(a) * rz
			verts.append(p + off)
			var nn := u * cos(a) * rz + v * sin(a) * rx
			norms.append(nn.normalized() if nn.length() > 1e-6 else t)
			if front != Vector3.ZERO:
				uvs.append(Vector2(0.5 + front_sign * (p + off).x / front.x, 1.0 - ((p + off).y - front.y) / front.z))
			else:
				uvs.append(Vector2(uv.x * float(k) / sides, uv.y * along / maxf(total, 0.001)))
			var sh := shade * (0.72 if folds > 0.0 and k % 2 == 0 and i > 0 else 1.0)
			cols.append(Color(sh, sh, sh))
	var w := sides + 1
	for i in n - 1:
		for k in sides:
			var a0 := i * w + k
			for q in [a0, a0 + 1, a0 + w, a0 + 1, a0 + w + 1, a0 + w]:
				idx.append(q)
	# Tampas (só em tubo fechado): leque a partir do centro.
	if arc >= 1.0:
		for e in [0, n - 1]:
			var c := verts.size()
			var o: int = e * w
			verts.append(rings[e][0])
			var dir := ((rings[1][0] as Vector3) - (rings[0][0] as Vector3)).normalized()
			norms.append(-dir if e == 0 else dir)
			uvs.append(uvs[o])
			cols.append(cols[o])
			for k in sides:
				if e == 0:
					idx.append_array([c, o + k + 1, o + k])
				else:
					idx.append_array([c, o + k, o + k + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func add(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


# --- caixas ---------------------------------------------------------------------------------

## Quantos metros cada textura cobre antes de repetir.
const TILE := {
	"madeira": 1.3, "tabua_escura": 1.3, "madeira_lisa": 1.0, "tabua_lisa": 1.0, "piso_sujo": 1.5,
	"forro": 1.6, "ladrilho": 1.2, "chao_porao": 2.4, "tijolo": 1.0, "pedra": 2.0, "telha": 1.6,
	"ferrugem": 1.6, "metal": 1.2, "terra": 2.0, "lama": 2.0, "palha": 0.8, "pano": 0.7, "pele": 0.5,
	"grama": 2.0, "asfalto": 3.0, "reboco_liso": 2.0, "liso": 1.0,
}
const WALL_TILE := 3.0  ## texturas de parede: 3 m de largura, um andar de altura
const GRAIN := ["madeira", "tabua_escura", "madeira_lisa", "tabua_lisa", "piso_sujo", "forro", "ferrugem"]


## Pontos de corte ao longo de um lado: um perto de cada ponta (para a sombra do canto) e o
## resto a cada ~1,5 m (a textura afim do PS1 entorta menos em pedaços pequenos).
static func _cuts(length: float, edge: float) -> Array:
	var out := [0.0]
	if edge > 0.0 and length > edge * 2.5:
		out.append(edge)
		var inner := length - edge * 2.0
		var n := clampi(int(inner / 1.5), 1, 40)
		for i in range(1, n):
			out.append(edge + inner * i / n)
		out.append(length - edge)
	else:
		var n := clampi(int(length / 1.5) + 1, 1, 40)
		for i in range(1, n):
			out.append(length * i / n)
	out.append(length)
	return out


## Caixa com textura em METROS (a densidade de pixels é a mesma no jogo todo), veio da madeira
## no sentido do comprimento e sombra assada nos cantos.
## `wall` = Vector2(altura da base deste pedaço, altura total da parede): textura de parede
## inteira, ancorada no chão. `fit` = a textura cobre cada face uma vez (portas).
static func box_mesh(size: Vector3, kind: String, wall := Vector2.ZERO, fit := false, only := -1, skip := -1) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var tile: float = TILE.get(kind, 1.5)
	var slab := size.y <= 0.26 and size.x > 1.2 and size.z > 1.2
	var ceil_like := kind == "forro"
	# Deslocamento da textura por tamanho: dois móveis lado a lado não ficam iguais.
	var shift := Vector2(fposmod(size.x * 3.7 + size.y * 1.3, 1.0), fposmod(size.z * 2.9 + size.y * 5.1, 1.0))
	if wall != Vector2.ZERO or size.x > 3.0 or size.z > 3.0:
		shift = Vector2.ZERO
	# [normal, eixo a (horizontal da textura), eixo b (vertical da textura, para cima)]
	var faces := [
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.LEFT, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
	]
	for fi in 6:
		if fi == skip or (only >= 0 and fi != only):
			continue
		var nrm: Vector3 = faces[fi][0]
		var ax: Vector3 = faces[fi][1]
		var bx: Vector3 = faces[fi][2]
		var la := absf(ax.dot(size))
		var lb := absf(bx.dot(size))
		var flat := absf(nrm.y) > 0.5
		var is_wall := wall != Vector2.ZERO
		var ca := _cuts(la, 0.5 if slab and flat else 0.0)
		var cb := _cuts(lb, 0.5 if slab and flat else (0.3 if is_wall else 0.0))
		# Veio ao longo do lado maior (a textura tem o veio na vertical).
		var turn := kind in GRAIN and la > lb and (flat or lb < 1.6)
		var base := verts.size()
		for j in cb.size():
			for i in ca.size():
				var a: float = ca[i]
				var b: float = cb[j]
				verts.append(nrm * absf(nrm.dot(size)) / 2.0 + ax * (a - la / 2.0) + bx * (b - lb / 2.0))
				norms.append(nrm)
				var uv := Vector2(a, lb - b) / tile + shift
				if turn:
					uv = Vector2(b, a) / tile + shift
				if is_wall and not flat:
					uv = Vector2((a - la / 2.0) / WALL_TILE, 1.0 - (wall.x + b) / wall.y)
				elif fit:
					uv = Vector2(a / la, 1.0 - b / lb)
				uvs.append(uv)
				var s := 1.0
				if slab and flat:
					var d := minf(minf(a, la - a), minf(b, lb - b))
					s = lerpf(0.42 if not ceil_like else 0.35, 1.0, clampf(d / 0.5, 0.0, 1.0))
				elif is_wall and not flat:
					var y := wall.x + b
					s = lerpf(0.5, 1.0, clampf(y / 0.3, 0.0, 1.0)) * lerpf(0.45, 1.0, clampf((wall.y - y) / 0.3, 0.0, 1.0))
				elif not flat and size.y > 0.25 and size.y < 3.0:
					s = lerpf(0.62, 1.0, clampf(b / minf(size.y, 0.8), 0.0, 1.0))
				cols.append(Color(s, s, s))
		var w := ca.size()
		for j in cb.size() - 1:
			for i in w - 1:
				var o := base + j * w + i
				idx.append_array([o, o + w, o + 1, o + 1, o + w, o + w + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
