class_name Props
extends LevelKit
## Móveis e objetos da casa com forma reconhecível (rodada 9: "blocos que parecem que só
## foram colocados" não servem; cada coisa tem que ser identificável de longe).
##
## Convenção: cada peça é montada num Node3D próprio com a origem no chão, encostada
## na parede pelas costas, e com a FRENTE para +Z local. `yaw` gira a peça: yaw 0 = frente
## para +Z; PI/2 = frente para +X; -PI/2 = frente para -X; PI = frente para -Z.

## Esconderijos de itens (caixa da privada, ralo da pia...): nome → {"give": Callable,
## "label": String}. O SitioBuilder decide o que vai dentro de cada um.
var stashes := {}
var rng := RandomNumberGenerator.new()

const PORCELANA := Color(0.66, 0.64, 0.56)
const PORCELANA_SUJA := Color(0.5, 0.45, 0.34)


func _node(at: Vector3, yaw: float, parent: Node3D = self) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	n.rotation.y = yaw
	return n


## Cilindro em pé (opcionalmente tronco de cone), filho de `parent`. `squash` achata em Z
## (para formas ovais, como o vaso sanitário).
func cyl(parent: Node3D, center: Vector3, r_top: float, r_bot: float, h: float, kind: String,
		tint := Color.WHITE, sides := 10, squash := 1.0, glow := 0.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = Tex.mat(kind, Vector2(maxf(r_top, r_bot) * 4.0, maxf(h, 0.2)), tint, glow)
	parent.add_child(mi)
	mi.position = center
	mi.scale.z = squash
	return mi


func torus(parent: Node3D, center: Vector3, r_in: float, r_out: float, kind: String, tint := Color.WHITE, squash := 1.0) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 14
	tm.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = Tex.mat(kind, Vector2.ONE, tint)
	parent.add_child(mi)
	mi.position = center
	mi.scale.z = squash
	return mi


## Esconderijo de item: interagir procura ali dentro. Vazio = só uma fala.
func _stash(name: String, at: Vector3, size: Vector3, prompt: String, empty_line: String, sound := "pano") -> void:
	var st := {"give": Callable(), "label": ""}
	stashes[name] = st
	var it := Interactable.create(self, at, size, prompt)
	it.used.connect(func(_p):
		Sfx.play(sound, -10.0)
		var give: Callable = st.give
		if give.is_valid():
			if give.call() == false:
				return  # mãos cheias: continua lá
			st.give = Callable()
			Sfx.play("pegar", -6.0)
		else:
			Game.say(empty_line))


## Caixa da privada: sem legenda nenhuma (pedido do Nick). Clique → a câmera aproxima;
## SEGURE o botão esquerdo e arraste o mouse para cima para levantar a tampa de louça.
## Soltou antes do fim, ela cai de volta (barulho). Levantou tudo: ela vai para o lado e
## dá para ver dentro. Se tiver item, ele fica lá dentro e se pega com [E].
## Botão direito desiste.
func _toilet_stash(name: String, n: Node3D, tank_lid: MeshInstance3D) -> void:
	var st := {"give": Callable(), "label": "", "model": ""}
	stashes[name] = st
	var it := Interactable.create(self, n.to_global(Vector3(0, 0.78, 0.1)), Vector3(0.55, 0.3, 0.35), "")
	it.click_only = true
	it.set_meta("kind", "privada")
	var base_pos := tank_lid.position
	var base_rot := tank_lid.rotation
	it.used.connect(func(pl):
		var p := pl as Player
		p.input_enabled = false
		p.zoom_to(n.to_global(Vector3(0, 0.7, 0.12)), 40.0, 0.45)
		# end: 0 = arrastando, 1 = levantou, 2 = desistiu
		var s := {"prog": 0.0, "drag": false, "end": 0, "peak": 0.0}
		p.input_hook = func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.button_index == MOUSE_BUTTON_LEFT:
					s.drag = mb.pressed
					if mb.pressed:
						Sfx.play("louca", -8.0)
				elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
					s.end = 2
			elif ev is InputEventMouseMotion and s.drag:
				s.prog = clampf(s.prog - (ev as InputEventMouseMotion).screen_relative.y * 0.0035, 0.0, 1.0)
				if s.prog >= 1.0:
					s.end = 1
		while s.end == 0 and is_instance_valid(p):
			await get_tree().process_frame
			var dt := get_process_delta_time()
			if not s.drag and s.prog > 0.0:
				# Pesada: sem segurar, cai de volta. Caiu de uma altura boa = barulho.
				s.peak = maxf(s.peak, s.prog)
				s.prog = move_toward(s.prog, 0.0, dt * 2.5)
				if s.prog <= 0.0 and s.peak > 0.25:
					Sfx.play("louca", 2.0)
					Game.emit_noise(n.global_position, 6.0)
					s.peak = 0.0
			# Sobe um pouco torta (segurando por um lado só).
			tank_lid.position = base_pos + Vector3(0, 0.14 * s.prog, 0.03 * s.prog)
			tank_lid.rotation = base_rot + Vector3(-0.25 * s.prog, 0, 0.12 * s.prog)
		if not is_instance_valid(p):
			return
		p.input_hook = Callable()
		if s.end == 2:
			tank_lid.position = base_pos
			tank_lid.rotation = base_rot
			p.zoom_reset(0.4)
			p.input_enabled = true
			return
		it.queue_free()
		st.gone = true  # aberta de vez: nada mais é escondido aqui
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_property(tank_lid, "position", Vector3(0.34, 0.33, 0.28), 0.45)
		tw.parallel().tween_property(tank_lid, "rotation", Vector3(0, 0.3, 1.35), 0.45)
		tw.tween_callback(func(): Sfx.play("louca", -4.0))
		tw.tween_interval(0.5)
		await tw.finished
		var give: Callable = st.give
		if give.is_valid():
			_stash_pickup(n.to_global(Vector3(0.02, 0.705, 0.1)), st)
		await get_tree().create_timer(0.4).timeout
		if is_instance_valid(p):
			p.zoom_reset(0.4)
			p.input_enabled = true)


## Ralo da pia: sem legenda. Clique → a câmera chega bem perto do ralo. Se tiver item,
## aparece um brilho lá no fundo; com o dedo não alcança. Com o carretel de linha NA MÃO
## dá para pescar (a linha fica presa lá e o carretel some).
func _drain_stash(name: String, n: Node3D) -> void:
	var st := {"give": Callable(), "label": "", "model": ""}
	stashes[name] = st
	var drain := n.to_global(Vector3(0, 0.873, 0.26))
	# Brilho dentro do ralo (só aparece se tiver algo lá).
	var glint := box(Vector3(0.006, 0.868, 0.262), Vector3(0.012, 0.004, 0.008), "liso", false, 1, Color.WHITE, n)
	glint.material_override = Tex.mat("liso", Vector2.ONE, Color(1.0, 0.9, 0.6), 3.0)
	glint.visible = false
	st["on_fill"] = func(): glint.visible = true
	st["on_empty"] = func(): glint.visible = false
	var it := Interactable.create(self, drain + Vector3(0, 0.03, 0), Vector3(0.3, 0.12, 0.3), "")
	it.click_only = true
	it.set_meta("kind", "ralo")
	it.used.connect(func(pl):
		var p := pl as Player
		p.input_enabled = false
		p.zoom_to(drain, 18.0, 0.45)
		await get_tree().create_timer(0.7).timeout
		var give: Callable = st.give
		if not give.is_valid():
			Game.say("Cabelo e gosma. Mais nada.")
		elif not Game.holding("linha"):
			Game.say("Tem alguma coisa presa lá no fundo. Com o dedo não alcanço.")
		else:
			Sfx.play("clique", -14.0, 0.2)
			await get_tree().create_timer(1.2).timeout
			Game.take_item("linha")  # a linha fica enroscada no ralo (libera o espaço)
			if give.call() != false:
				st.give = Callable()
				glint.visible = false
				Sfx.play("pegar", -6.0)
			else:
				Game.give_item("linha")
		await get_tree().create_timer(0.9).timeout
		if is_instance_valid(p):
			p.zoom_reset(0.4)
			p.input_enabled = true)


## Item que apareceu num esconderijo (dentro da caixa da privada): pega com [E].
func _stash_pickup(at: Vector3, st: Dictionary, parent: Node3D = self) -> Interactable:
	var id: String = st.model
	var ms := ItemModels.size_of(id)
	var pick := Interactable.create(parent, at + Vector3(0, ms.y / 2.0, 0), ms + Vector3(0.2, 0.2, 0.2), "Pegar " + String(st.label).to_lower())
	var holder := Node3D.new()
	pick.add_child(holder)
	holder.position.y = -ms.y / 2.0
	ItemModels.build(id, holder)
	ItemModels.sparkle(holder, ms)
	pick.used.connect(func(_p):
		var give: Callable = st.give
		if give.call() == false:
			return
		st.give = Callable()
		Sfx.play("pegar", -6.0)
		pick.queue_free())
	return pick


## Esconderijo novo (rodada 12): devolve o dicionário do stash. O item só aparece quando
## o jogador abre o lugar (gaveta, forno, pote...). Sem legenda: nada de "tem algo aqui".
func _new_stash(name: String) -> Dictionary:
	var st := {"give": Callable(), "label": "", "model": ""}
	stashes[name] = st
	return st


## Mostra o item do stash (se tiver) em `local` dentro de `holder` (que pode se mexer:
## a gaveta leva o item junto).
func _reveal(st: Dictionary, holder: Node3D, local: Vector3) -> void:
	var give: Callable = st.give
	if give.is_valid() and not st.get("shown", false):
		st.shown = true
		_stash_pickup(holder.to_global(local), st, holder)


## Gaveta de verdade (caixa com frente, fundo e laterais) que desliza para fora com um
## clique e mostra o que tem dentro. Clicar de novo fecha. `n` = móvel; `c` = centro da
## frente em coordenadas do móvel (frente para +Z).
func _drawer(n: Node3D, c: Vector3, w: float, h: float, d: float, col: Color, stash_name: String) -> void:
	var st := _new_stash(stash_name)
	var dr := Node3D.new()
	n.add_child(dr)
	dr.position = c
	var dk := col.darkened(0.12)
	box(Vector3(0, 0, 0), Vector3(w, h, 0.016), "madeira", false, 1, dk, dr)                          # frente
	box(Vector3(0, -h / 2.0 + 0.01, -d / 2.0), Vector3(w - 0.04, 0.01, d - 0.03), "madeira", false, 1, dk.darkened(0.3), dr)  # fundo
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (w / 2.0 - 0.02), -0.02, -d / 2.0), Vector3(0.012, h - 0.06, d - 0.03), "madeira", false, 1, dk, dr)
	box(Vector3(0, -0.02, -d + 0.02), Vector3(w - 0.04, h - 0.06, 0.012), "madeira", false, 1, dk, dr)
	for px in ([0.0] if w < 0.6 else [-w * 0.25, w * 0.25]):
		box(Vector3(px, 0, 0.017), Vector3(0.06, 0.015, 0.02), "metal", false, 1, Color(0.5, 0.42, 0.25), dr)
	var it := Interactable.create(dr, dr.global_position, Vector3(w, h, 0.06), "")
	it.click_only = true
	it.set_meta("kind", "gaveta")
	it.set_meta("stash", stash_name)
	var state := {"open": false, "busy": false}
	it.used.connect(func(_p):
		if state.busy:
			return
		state.busy = true
		state.open = not state.open
		Sfx.play("gaveta_abre" if state.open else "gaveta_fecha", -9.0)
		if state.open:
			_reveal(st, dr, Vector3(rng.randf_range(-w * 0.2, w * 0.2), -h / 2.0 + 0.016, -d / 2.0))
		var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(dr, "position:z", c.z + (d * 0.7 if state.open else 0.0), 0.35)
		tw.tween_callback(func(): state.busy = false))


# --- banheiro ------------------------------------------------------------------------------

## Vaso sanitário com caixa acoplada (a tampa da caixa esconde coisas).
func _toilet(at: Vector3, yaw: float, stash_name := "") -> void:
	var n := _node(at, yaw)
	var c := PORCELANA
	# Caixa d'água encostada na parede, com tampa e alavanca da descarga.
	# Caixa oca (4 paredes + fundo) para dar para ver dentro quando tirar a tampa.
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.2, 0.6, 0.1), Vector3(0.04, 0.36, 0.18), "liso", false, 1, c, n)
	for sz in [-1.0, 1.0]:
		box(Vector3(0, 0.6, 0.1 + sz * 0.07), Vector3(0.44, 0.36, 0.04), "liso", false, 1, c, n)
	box(Vector3(0, 0.44, 0.1), Vector3(0.44, 0.04, 0.18), "liso", false, 1, c, n)
	box(Vector3(0, 0.74, 0.1), Vector3(0.36, 0.005, 0.1), "liso", false, 1, Color(0.1, 0.08, 0.04), n)   # água podre
	_bar(n, Vector3(-0.12, 0.6, 0.1), Vector3(0.05, 0.74, 0.1), 0.006, _iron_mat(Color(0.4, 0.35, 0.25)))  # boia
	cyl(n, Vector3(0.07, 0.72, 0.1), 0.035, 0.035, 0.05, "ferrugem", Color.WHITE, 8)
	var tank_lid := box(Vector3(0, 0.8, 0.1), Vector3(0.48, 0.04, 0.22), "liso", false, 1, c.darkened(0.05), n)
	box(Vector3(-0.16, 0.73, 0.2), Vector3(0.07, 0.015, 0.02), "metal", false, 1, Color(0.55, 0.55, 0.5), n)
	# Pé (tronco oval) e bacia (mais larga em cima).
	cyl(n, Vector3(0, 0.17, 0.36), 0.12, 0.15, 0.34, "liso", c, 10, 1.3)
	cyl(n, Vector3(0, 0.36, 0.4), 0.2, 0.13, 0.1, "liso", c, 12, 1.3)
	# Água encardida lá dentro e o assento de madeira (argola) com a tampa levantada.
	cyl(n, Vector3(0, 0.405, 0.41), 0.15, 0.15, 0.005, "liso", Color(0.22, 0.18, 0.1), 12, 1.3)
	torus(n, Vector3(0, 0.42, 0.41), 0.12, 0.2, "madeira", Color(0.8, 0.75, 0.65), 1.3)
	# Tampa do assento fechada (levantada ela escondia a caixa de quem olha de frente).
	cyl(n, Vector3(0, 0.445, 0.41), 0.2, 0.2, 0.025, "madeira", Color(0.8, 0.75, 0.65), 12, 1.3)
	# Cano até a parede e uma escorrida de ferrugem.
	_bar(n, Vector3(0.12, 0.25, 0.0), Vector3(0.12, 0.25, 0.25), 0.015, _iron_mat(Color(0.3, 0.25, 0.2)))
	box(Vector3(0.1, 0.5, 0.191), Vector3(0.04, 0.16, 0.004), "liso", false, 1, Color(0.35, 0.2, 0.08), n)
	_solid(n, Vector3(0, 0.4, 0.27), Vector3(0.46, 0.8, 0.54))
	if stash_name != "":
		_toilet_stash(stash_name, n, tank_lid)


## Pia de coluna: bacia com ralo, torneira, e um espelho rachado em cima.
func _sink(at: Vector3, yaw: float, stash_name := "") -> void:
	var n := _node(at, yaw)
	var c := PORCELANA
	cyl(n, Vector3(0, 0.36, 0.22), 0.07, 0.1, 0.72, "liso", c, 10)                       # coluna
	# Bacia arredondada (oval, mais larga em cima), com a borda grossa e a cuba funda.
	cyl(n, Vector3(0, 0.79, 0.26), 0.29, 0.17, 0.16, "liso", c, 14, 0.75)
	torus(n, Vector3(0, 0.87, 0.26), 0.22, 0.3, "liso", c, 0.75)
	box(Vector3(0, 0.93, 0.05), Vector3(0.6, 0.16, 0.05), "liso", false, 1, c, n)         # espelho de trás
	cyl(n, Vector3(0, 0.84, 0.26), 0.23, 0.1, 0.06, "liso", c.darkened(0.25), 14, 0.75)    # fundo da cuba (sombra)
	cyl(n, Vector3(0, 0.873, 0.26), 0.024, 0.024, 0.004, "liso", Color(0.02, 0.02, 0.02), 8)  # ralo
	box(Vector3(0.05, 0.872, 0.3), Vector3(0.012, 0.003, 0.12), "liso", false, 1, Color(0.35, 0.25, 0.12), n)  # ferrugem escorrida
	# Torneira: cano, bica e duas cruzetas.
	var metal := _iron_mat(Color(0.6, 0.6, 0.58))
	_bar(n, Vector3(0, 0.86, 0.1), Vector3(0, 0.99, 0.1), 0.012, metal)
	_bar(n, Vector3(0, 0.98, 0.1), Vector3(0, 0.95, 0.2), 0.01, metal)
	for sx in [-0.13, 0.13]:
		_bar(n, Vector3(sx, 0.86, 0.11), Vector3(sx, 0.9, 0.11), 0.01, metal)
		box(Vector3(sx, 0.905, 0.11), Vector3(0.06, 0.012, 0.012), "metal", false, 1, Color(0.6, 0.6, 0.58), n)
	# Espelho com moldura e rachaduras.
	box(Vector3(0, 1.5, 0.015), Vector3(0.5, 0.64, 0.03), "madeira", false, 1, Color.WHITE, n)
	box(Vector3(0, 1.5, 0.033), Vector3(0.42, 0.55, 0.005), "liso", false, 1, Color(0.32, 0.36, 0.36), n)
	for k in 3:
		var crack := box(Vector3(-0.05 + k * 0.05, 1.52, 0.037), Vector3(0.006, 0.3 - k * 0.06, 0.002), "liso", false, 1, Color(0.05, 0.05, 0.05), n)
		crack.rotation.z = -0.6 + k * 0.55
	_solid(n, Vector3(0, 0.45, 0.24), Vector3(0.56, 0.9, 0.42))
	if stash_name != "":
		_drain_stash(stash_name, n)


## Banheira de pés de garra (ferro pintado por fora, louça encardida por dentro).
## Origem no centro, comprimento em X. Deitado dentro dela é um esconderijo.
func _bathtub(c: Vector3) -> void:
	var n := _node(c, 0.0)
	var L := 1.7
	var W := 0.8
	var base := 0.14   # altura dos pés
	var H := 0.62
	var out := Color(0.24, 0.3, 0.26)    # verde escuro descascado
	var inn := PORCELANA_SUJA
	var t := 0.06
	# Fundo e laterais compridas (casca de fora + face de louça de dentro).
	box(Vector3(0, base + 0.03, 0), Vector3(L - 0.2, 0.06, W - 0.1), "liso", false, 1, inn, n)
	for sz in [-1.0, 1.0]:
		box(Vector3(0, base + H / 2.0, sz * (W / 2.0 - t / 2.0)), Vector3(L - 0.3, H, t), "liso", false, 1, out, n)
		box(Vector3(0, base + H / 2.0 + 0.02, sz * (W / 2.0 - t - 0.005)), Vector3(L - 0.3, H - 0.04, 0.01), "liso", false, 1, inn, n)
		# Borda enrolada por cima.
		_bar(n, Vector3(-L / 2.0 + 0.15, base + H, sz * (W / 2.0 - 0.02)), Vector3(L / 2.0 - 0.15, base + H, sz * (W / 2.0 - 0.02)), 0.035, Tex.mat("liso", Vector2.ONE, PORCELANA))
	# Pontas arredondadas (meio-cilindros achatados).
	for sx in [-1.0, 1.0]:
		var e := cyl(n, Vector3(sx * (L / 2.0 - 0.15), base + H / 2.0, 0), W / 2.0, W / 2.0 - 0.04, H, "liso", out, 14)
		e.scale = Vector3(0.38, 1.0, 1.0)
		torus(n, Vector3(sx * (L / 2.0 - 0.15), base + H, 0), W / 2.0 - 0.06, W / 2.0, "liso", PORCELANA).scale = Vector3(0.38, 1.0, 1.0)
	# Pés de garra: perna curva + bola.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(sx * (L / 2.0 - 0.25), 0, sz * (W / 2.0 - 0.12))
			cyl(n, p + Vector3(0, base * 0.6, 0), 0.05, 0.025, base * 0.8, "metal", Color(0.4, 0.35, 0.2), 6)
			cyl(n, p + Vector3(sz * 0.0, 0.025, 0), 0.035, 0.035, 0.05, "metal", Color(0.4, 0.35, 0.2), 6)
	# Torneira na ponta (-X): dois canos que sobem do chão e a bica sobre a borda.
	var metal := _iron_mat(Color(0.55, 0.52, 0.45))
	for sz in [-0.1, 0.1]:
		_bar(n, Vector3(-L / 2.0 - 0.04, 0.0, sz), Vector3(-L / 2.0 - 0.04, base + H + 0.12, sz), 0.013, metal)
	_bar(n, Vector3(-L / 2.0 - 0.04, base + H + 0.12, -0.1), Vector3(-L / 2.0 - 0.04, base + H + 0.12, 0.1), 0.013, metal)
	_bar(n, Vector3(-L / 2.0 - 0.04, base + H + 0.12, 0), Vector3(-L / 2.0 + 0.12, base + H + 0.05, 0), 0.012, metal)
	# Crosta escura no fundo e uma corrente de tampa de ralo pendurada.
	box(Vector3(0.25, base + 0.065, 0.05), Vector3(0.8, 0.005, 0.45), "liso", false, 1, Color(0.22, 0.08, 0.04), n)
	_bar(n, Vector3(-L / 2.0 + 0.2, base + H, 0.25), Vector3(-L / 2.0 + 0.25, base + 0.1, 0.2), 0.004, metal)
	_solid(n, Vector3(0, (base + H) / 2.0, 0), Vector3(L, base + H, W))
	var hs := HideSpot.make(self, c + Vector3(0, 0.4, -W / 2.0 - 0.15), Vector3(L, 0.8, 0.3),
		c + Vector3(0, base + 0.08, 0), c + Vector3(0, 0.1, -W / 2.0 - 0.7), "Deitar na banheira")
	hs.eye_height = 0.5
	hs.look_yaw = 0.0  # olhando para -Z (a porta do banheiro fica para lá)


# --- sala ----------------------------------------------------------------------------------

## Sofá (ou poltrona com `seats` = 1): pés, base, almofadas separadas, encosto e braços.
## Um rasgo com espuma aparecendo.
func _sofa(at: Vector3, yaw: float, seats := 3, col := Color(0.42, 0.3, 0.26)) -> void:
	var n := _node(at, yaw)
	var sw := 0.72
	var L := seats * sw + 0.36
	var D := 0.88
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * (L / 2.0 - 0.08), 0.05, sz * (D / 2.0 - 0.08)), Vector3(0.06, 0.1, 0.06), "madeira", false, 1, Color.WHITE, n)
	box(Vector3(0, 0.22, 0.02), Vector3(L, 0.24, D - 0.04), "pano", false, 1, col.darkened(0.15), n)
	for i in seats:
		var x := -seats * sw / 2.0 + sw / 2.0 + i * sw
		var cush := box(Vector3(x, 0.41, 0.07), Vector3(sw - 0.03, 0.14, 0.62), "pano", false, 1, col, n)
		cush.rotation.z = (0.03 if i % 2 == 0 else -0.02)
		var back := box(Vector3(x, 0.66, -0.24), Vector3(sw - 0.04, 0.4, 0.16), "pano", false, 1, col, n)
		back.rotation.x = -0.15
	box(Vector3(0, 0.6, -D / 2.0 + 0.1), Vector3(L, 0.6, 0.2), "pano", false, 1, col.darkened(0.1), n)   # encosto
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (L / 2.0 - 0.09), 0.48, 0.0), Vector3(0.18, 0.34, D), "pano", false, 1, col.darkened(0.05), n)
		cyl(n, Vector3(sx * (L / 2.0 - 0.09), 0.65, 0.0), 0.09, 0.09, D, "pano", col.darkened(0.05), 8).rotation.x = PI / 2.0
	# Rasgo na almofada do meio: espuma amarelada saindo.
	box(Vector3(0.05, 0.485, 0.15), Vector3(0.22, 0.02, 0.12), "liso", false, 1, Color(0.62, 0.55, 0.3), n)
	_solid(n, Vector3(0, 0.45, 0), Vector3(L, 0.9, D))


## Rack de madeira com videocassete e fitas, e a TV de tubo em cima, virada para `tv_yaw`
## (yaw absoluto). Antenas de coelho em V.
func _tv_rack(at: Vector3, yaw: float, tv_yaw: float) -> void:
	var n := _node(at, yaw)
	var W := 1.2
	var D := 0.45
	var H := 0.55
	box(Vector3(0, H - 0.02, 0), Vector3(W, 0.04, D), "madeira", false, 1, Color.WHITE, n)
	box(Vector3(0, 0.1, 0), Vector3(W, 0.03, D), "madeira", false, 1, Color.WHITE, n)
	box(Vector3(0, 0.3, 0), Vector3(W - 0.06, 0.025, D - 0.02), "madeira", false, 1, Color.WHITE, n)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (W / 2.0 - 0.02), H / 2.0, 0), Vector3(0.04, H, D), "madeira", false, 1, Color.WHITE, n)
	box(Vector3(0, H / 2.0, -D / 2.0 + 0.01), Vector3(W, H, 0.02), "tabua_escura", false, 1, Color.WHITE, n)
	# Videocassete com o relógio verde piscando "12:00" e fitas VHS empilhadas.
	box(Vector3(-0.2, 0.355, 0.02), Vector3(0.42, 0.08, 0.3), "liso", false, 1, Color(0.08, 0.08, 0.09), n)
	box(Vector3(-0.28, 0.36, 0.172), Vector3(0.18, 0.012, 0.004), "liso", false, 1, Color(0.02, 0.02, 0.02), n)
	box(Vector3(-0.07, 0.37, 0.172), Vector3(0.07, 0.022, 0.004), "liso", false, 1, Color.WHITE, n) \
		.material_override = Tex.mat("liso", Vector2.ONE, Color(0.2, 0.9, 0.3), 1.5)
	for i in 4:
		box(Vector3(0.3, 0.135 + i * 0.03, 0.02), Vector3(0.19, 0.028, 0.105), "liso", false, 1, Color(0.06, 0.06, 0.06) if i % 2 else Color(0.5, 0.48, 0.42), n)
	_solid(n, Vector3(0, H / 2.0, 0), Vector3(W, H, D))
	# TV de tubo (madeira por fora, tela abaulada escura) em cima do rack.
	var tv := _node(at + Vector3(0, H, 0), tv_yaw)
	box(Vector3(0, 0.25, 0.02), Vector3(0.66, 0.5, 0.4), "madeira", false, 1, Color(0.7, 0.6, 0.5), tv)
	box(Vector3(0, 0.24, -0.27), Vector3(0.46, 0.38, 0.18), "liso", false, 1, Color(0.18, 0.17, 0.16), tv)   # traseira do tubo
	box(Vector3(-0.08, 0.25, 0.225), Vector3(0.48, 0.42, 0.012), "liso", false, 1, Color(0.12, 0.11, 0.1), tv)  # moldura
	var scr := _ball_mesh(tv, Vector3(-0.08, 0.25, 0.225), Vector3(0.42, 0.34, 0.06))
	scr.material_override = Tex.mat("liso", Vector2.ONE, Color(0.1, 0.13, 0.12), 0.25)
	box(Vector3(-0.2, 0.36, 0.25), Vector3(0.08, 0.02, 0.003), "liso", false, 1, Color(0.5, 0.55, 0.55), tv)    # reflexo
	# Painel lateral: dois botões redondos e a grade do alto-falante.
	for k in 2:
		cyl(tv, Vector3(0.24, 0.36 - k * 0.09, 0.225), 0.025, 0.025, 0.03, "liso", Color(0.15, 0.13, 0.1), 8).rotation.x = PI / 2.0
	for k in 4:
		box(Vector3(0.24, 0.17 - k * 0.025, 0.223), Vector3(0.09, 0.008, 0.004), "liso", false, 1, Color(0.05, 0.05, 0.05), tv)
	# Antena: base redonda e duas varetas em V.
	cyl(tv, Vector3(0, 0.515, -0.05), 0.05, 0.06, 0.03, "liso", Color(0.1, 0.1, 0.1), 8)
	var metal := _iron_mat(Color(0.7, 0.7, 0.7))
	_bar(tv, Vector3(0, 0.53, -0.05), Vector3(-0.22, 0.95, -0.1), 0.004, metal)
	_bar(tv, Vector3(0, 0.53, -0.05), Vector3(0.26, 0.9, -0.05), 0.004, metal)


func _ball_mesh(parent: Node3D, pos: Vector3, size: Vector3) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	parent.add_child(mi)
	mi.position = pos
	mi.scale = size
	return mi


# --- móveis genéricos ---------------------------------------------------------------------

## Cômoda / criado-mudo: corpo, tampo saliente, gavetas com puxador, pés.
func _dresser(at: Vector3, yaw: float, w: float, h: float, d: float, drawers := 3, col := Color.WHITE, stash := "") -> void:
	var n := _node(at, yaw)
	var legs := 0.08
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * (w / 2.0 - 0.04), legs / 2.0, sz * (d / 2.0 - 0.04)), Vector3(0.05, legs, 0.05), "tabua_escura", false, 1, Color.WHITE, n)
	box(Vector3(0, legs + (h - legs - 0.03) / 2.0, 0), Vector3(w, h - legs - 0.03, d), "madeira", false, 1, col, n)
	box(Vector3(0, h - 0.015, 0.01), Vector3(w + 0.04, 0.03, d + 0.03), "tabua_escura", false, 1, Color.WHITE, n)
	var dh := (h - legs - 0.08) / drawers
	if stash == "":
		# Rodada 18 (Nick): TODA cômoda tem gaveta que abre (a maioria vazia; algumas
		# entram no sorteio de balas/bandagens).
		stash = "gaveta_%d" % stashes.size()
	if stash != "":
		# Gavetas de verdade, que abrem (o corpo do móvel fica oco na frente).
		for i in drawers:
			var y := legs + 0.03 + dh * (i + 0.5)
			_drawer(n, Vector3(0, y, d / 2.0 + 0.008), w - 0.06, dh - 0.03, d * 0.8, col, "%s_%d" % [stash, i])
		_solid(n, Vector3(0, h / 2.0, 0), Vector3(w, h, d))
		return
	for i in drawers:
		var y := legs + 0.03 + dh * (i + 0.5)
		box(Vector3(0, y, d / 2.0 + 0.008), Vector3(w - 0.06, dh - 0.03, 0.016), "madeira", false, 1, col.darkened(0.12), n)
		for px in ([0.0] if w < 0.6 else [-w * 0.25, w * 0.25]):
			box(Vector3(px, y, d / 2.0 + 0.025), Vector3(0.06, 0.015, 0.02), "metal", false, 1, Color(0.5, 0.42, 0.25), n)
	# Uma gaveta entreaberta.
	if drawers > 1:
		box(Vector3(0, legs + 0.03 + dh * (drawers - 0.5), d / 2.0 + 0.06), Vector3(w - 0.06, dh - 0.03, 0.016), "madeira", false, 1, col.darkened(0.12), n)
	_solid(n, Vector3(0, h / 2.0, 0), Vector3(w, h, d))


## Estante com prateleiras. `style`: "books" (livros), "china" (louça, portas de vidro)
## ou "pantry" (despensa: potes de vidro, latas e sacos).
func _bookshelf(at: Vector3, yaw: float, w: float, h: float, d: float, style := "books") -> Node3D:
	var china := style == "china"
	var n := _node(at, yaw)
	var k := "tabua_escura"
	box(Vector3(0, h / 2.0, -d / 2.0 + 0.01), Vector3(w, h, 0.02), k, false, 1, Color.WHITE, n)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (w / 2.0 - 0.02), h / 2.0, 0), Vector3(0.04, h, d), k, false, 1, Color.WHITE, n)
	var shelves := int(h / 0.42)
	var colors := [Color(0.4, 0.1, 0.08), Color(0.15, 0.2, 0.3), Color(0.35, 0.3, 0.15), Color(0.12, 0.25, 0.12), Color(0.5, 0.45, 0.35)]
	for i in shelves + 1:
		var y := 0.04 + i * (h - 0.06) / shelves
		box(Vector3(0, y, 0), Vector3(w - 0.04, 0.03, d - 0.02), k, false, 1, Color.WHITE, n)
		if i == shelves:
			break
		if china and i == 0:
			continue  # prateleira de baixo da cristaleira fica vazia (é onde vai o pé de cabra)
		var x := -w / 2.0 + 0.06
		while x < w / 2.0 - 0.1:
			if china:
				# Pratos em pé e xícaras.
				cyl(n, Vector3(x + 0.08, y + 0.11, -d / 2.0 + 0.06), 0.09, 0.09, 0.012, "liso", PORCELANA, 10).rotation.x = PI / 2.0 - 0.15
				cyl(n, Vector3(x + 0.08, y + 0.05, 0.05), 0.03, 0.025, 0.06, "liso", PORCELANA, 8)
				x += 0.2
			elif style == "pantry":
				var r := rng.randf()
				if r < 0.2:
					x += 0.15  # vão vazio
				elif r < 0.55:
					# Pote de vidro com conserva escura e tampa.
					cyl(n, Vector3(x + 0.06, y + 0.1, 0.0), 0.05, 0.05, 0.17, "liso", Color(0.35, 0.3, 0.15), 8, 1.0, 0.05)
					cyl(n, Vector3(x + 0.06, y + 0.195, 0.0), 0.052, 0.052, 0.02, "metal", Color(0.5, 0.45, 0.3), 8)
					x += 0.13
				elif r < 0.85:
					# Lata enferrujada com rótulo.
					cyl(n, Vector3(x + 0.05, y + 0.075, 0.03), 0.04, 0.04, 0.12, "ferrugem", Color.WHITE, 8)
					cyl(n, Vector3(x + 0.05, y + 0.075, 0.03), 0.041, 0.041, 0.06, "liso", [Color(0.5, 0.1, 0.08), Color(0.2, 0.3, 0.45)][rng.randi() % 2], 8)
					x += 0.1
				else:
					# Saco de farinha/feijão.
					var sk := box(Vector3(x + 0.1, y + 0.13, 0.0), Vector3(0.18, 0.24, d - 0.12), "pano", false, 1, Color(0.6, 0.55, 0.4), n)
					sk.rotation.z = rng.randf_range(-0.1, 0.1)
					x += 0.21
			else:
				if rng.randf() < 0.15:
					x += 0.12  # buraco na fileira
					continue
				var bw := rng.randf_range(0.03, 0.06)
				var bh := rng.randf_range(0.2, 0.3)
				var b := box(Vector3(x + bw / 2.0, y + 0.015 + bh / 2.0, 0.02), Vector3(bw, bh, d - 0.1), "liso", false, 1, colors[rng.randi() % colors.size()], n)
				if rng.randf() < 0.1:
					b.rotation.z = 0.35  # livro tombado
				x += bw + 0.005
	if china:
		# Portas de vidro com dobradiça nas laterais (giram para abrir).
		var doors := []
		for sx in [-1.0, 1.0]:
			var hinge := Node3D.new()
			n.add_child(hinge)
			hinge.position = Vector3(sx * w / 2.0, 0, d / 2.0)
			box(Vector3(-sx * w / 4.0, h / 2.0, 0), Vector3(w / 2.0 - 0.02, h - 0.04, 0.01), "liso", false, 1, Color(0.3, 0.35, 0.35), hinge) \
				.material_override = Tex.mat("liso", Vector2.ONE, Color(0.25, 0.3, 0.3, 0.35), 0.05)
			box(Vector3(-sx * (w / 2.0 - 0.06), h / 2.0, 0.015), Vector3(0.02, 0.08, 0.02), "metal", false, 1, Color(0.55, 0.45, 0.25), hinge)
			doors.append(hinge)
		n.set_meta("doors", doors)
	_solid(n, Vector3(0, h / 2.0, 0), Vector3(w, h, d))
	return n


## Mesa com 4 pés (e gaveta, se `drawer`).
func _table(at: Vector3, yaw: float, w: float, d: float, h := 0.78, drawer := false, col := Color.WHITE) -> void:
	var n := _node(at, yaw)
	box(Vector3(0, h - 0.025, 0), Vector3(w, 0.05, d), "madeira", false, 1, col, n)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * (w / 2.0 - 0.06), (h - 0.05) / 2.0, sz * (d / 2.0 - 0.06)), Vector3(0.06, h - 0.05, 0.06), "madeira", false, 1, col, n)
	box(Vector3(0, h - 0.1, d / 2.0 - 0.04), Vector3(w - 0.14, 0.1, 0.02), "madeira", false, 1, col.darkened(0.1), n)
	if drawer:
		box(Vector3(w * 0.25, h - 0.11, d / 2.0 - 0.02), Vector3(0.4, 0.08, 0.02), "madeira", false, 1, col.darkened(0.2), n)
		box(Vector3(w * 0.25, h - 0.11, d / 2.0), Vector3(0.05, 0.012, 0.015), "metal", false, 1, Color(0.5, 0.42, 0.25), n)
	_solid(n, Vector3(0, h / 2.0, 0), Vector3(w, h, d))


## Cadeira de madeira (encosto para -Z local).
func _chair(at: Vector3, yaw: float, tipped := false) -> void:
	var n := _node(at, yaw)
	box(Vector3(0, 0.45, 0), Vector3(0.42, 0.04, 0.42), "madeira", false, 1, Color.WHITE, n)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(sx * 0.18, 0.22, sz * 0.18), Vector3(0.04, 0.45, 0.04), "madeira", false, 1, Color.WHITE, n)
		box(Vector3(sx * 0.18, 0.72, -0.19), Vector3(0.04, 0.55, 0.04), "madeira", false, 1, Color.WHITE, n)
	for k in 2:
		box(Vector3(0, 0.66 + k * 0.2, -0.19), Vector3(0.36, 0.06, 0.02), "madeira", false, 1, Color.WHITE, n)
	if tipped:
		n.rotation.x = -PI / 2.0
		n.position.y += 0.2
	else:
		_solid(n, Vector3(0, 0.25, 0), Vector3(0.42, 0.5, 0.42))


## Cama de solteiro com cabeceira, colchão, travesseiro e cobertor amarrotado.
func _single_bed(at: Vector3, yaw: float, blanket: Color) -> void:
	var n := _node(at, yaw)
	var w := 0.9
	var l := 1.8
	box(Vector3(0, 0.2, 0), Vector3(w, 0.12, l), "madeira", false, 1, Color.WHITE, n)
	box(Vector3(0, 0.33, 0), Vector3(w - 0.06, 0.14, l - 0.06), "pano", false, 1, Color(0.6, 0.57, 0.5), n)
	box(Vector3(0, 0.43, -l / 2.0 + 0.22), Vector3(0.5, 0.08, 0.3), "pano", false, 1, Color(0.65, 0.62, 0.55), n)
	var bl := box(Vector3(0.02, 0.42, 0.25), Vector3(w - 0.02, 0.06, l * 0.6), "pano", false, 1, blanket, n)
	bl.rotation.z = 0.04
	box(Vector3(w / 2.0 + 0.01, 0.3, 0.25), Vector3(0.02, 0.24, l * 0.6), "pano", false, 1, blanket.darkened(0.1), n)  # pendendo
	box(Vector3(0, 0.45, -l / 2.0), Vector3(w + 0.06, 0.9, 0.05), "madeira", false, 1, Color.WHITE, n)
	box(Vector3(0, 0.3, l / 2.0), Vector3(w + 0.06, 0.6, 0.05), "madeira", false, 1, Color.WHITE, n)
	_solid(n, Vector3(0, 0.25, 0), Vector3(w, 0.5, l))


## Caixa de papelão (aberta ou fechada com fita).
func _carton(at: Vector3, yaw: float, s: Vector3, open := false) -> void:
	var n := _node(at, yaw)
	var c := Color(0.55, 0.42, 0.26)
	box(Vector3(0, s.y / 2.0, 0), s, "liso", false, 1, c, n)
	if open:
		for sz in [-1.0, 1.0]:
			var flap := box(Vector3(0, s.y + 0.08, sz * (s.z / 2.0 + 0.04)), Vector3(s.x, 0.18, 0.01), "liso", false, 1, c.darkened(0.1), n)
			flap.rotation.x = sz * 0.6
		box(Vector3(0, s.y + 0.002, 0), Vector3(s.x - 0.04, 0.002, s.z - 0.04), "liso", false, 1, Color(0.08, 0.06, 0.04), n)
	else:
		box(Vector3(0, s.y + 0.002, 0), Vector3(0.06, 0.004, s.z + 0.004), "liso", false, 1, Color(0.7, 0.65, 0.45), n)
	_solid(n, Vector3(0, s.y / 2.0, 0), s)


# --- depósito: móveis cobertos com lençol --------------------------------------------------
# Cada um tem silhueta clara do que está embaixo e uma parte aparecendo (pé de madeira,
# teclas do piano, moldura do espelho): não são "blocos cinza".

const LENCOL := Color(0.62, 0.6, 0.54)


## Dobras do lençol caindo até o chão em volta de uma caixa (w x d), da altura h.
func _sheet_skirt(n: Node3D, center: Vector3, w: float, d: float, h: float) -> void:
	for sz in [-1.0, 1.0]:
		var x := -w / 2.0
		while x < w / 2.0:
			var fw := rng.randf_range(0.12, 0.22)
			var f := box(center + Vector3(x + fw / 2.0, h / 2.0, sz * (d / 2.0 + 0.012)), Vector3(fw, h, 0.02), "pano", false, 1, LENCOL.darkened(rng.randf_range(0.0, 0.15)), n)
			f.rotation.y = rng.randf_range(-0.2, 0.2)
			x += fw * 0.85
	for sx in [-1.0, 1.0]:
		var z := -d / 2.0
		while z < d / 2.0:
			var fw := rng.randf_range(0.12, 0.22)
			var f := box(center + Vector3(sx * (w / 2.0 + 0.012), h / 2.0, z + fw / 2.0), Vector3(0.02, h, fw), "pano", false, 1, LENCOL.darkened(rng.randf_range(0.0, 0.15)), n)
			f.rotation.y = rng.randf_range(-0.2, 0.2)
			z += fw * 0.85


## Poltrona coberta: assento, encosto alto e braços marcando o lençol; pés torneados de fora.
func _covered_armchair(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	box(Vector3(0, 0.45, 0.05), Vector3(0.8, 0.12, 0.7), "pano", false, 1, LENCOL, n)
	var back := box(Vector3(0, 0.85, -0.3), Vector3(0.78, 0.75, 0.16), "pano", false, 1, LENCOL, n)
	back.rotation.x = -0.1
	cyl(n, Vector3(0, 1.22, -0.33), 0.39, 0.39, 0.16, "pano", LENCOL, 10).rotation = Vector3(PI / 2.0, 0, 0)  # topo arredondado
	for sx in [-1.0, 1.0]:
		cyl(n, Vector3(sx * 0.4, 0.62, 0.02), 0.08, 0.08, 0.72, "pano", LENCOL.darkened(0.05), 8).rotation.x = PI / 2.0
	_sheet_skirt(n, Vector3(0, 0.12, 0.0), 0.84, 0.74, 0.4)
	for sx in [-1.0, 1.0]:
		cyl(n, Vector3(sx * 0.33, 0.05, 0.3), 0.03, 0.02, 0.1, "madeira", Color.WHITE, 6)
	_solid(n, Vector3(0, 0.6, 0), Vector3(0.9, 1.2, 0.8))


## Piano de armário com o lençol escorregado: teclado e frente de madeira aparecendo.
func _covered_piano(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var W := 1.45
	var D := 0.55
	var H := 1.25
	box(Vector3(0, H / 2.0, -0.05), Vector3(W, H, D - 0.1), "tabua_escura", false, 1, Color.WHITE, n)
	box(Vector3(0, 0.72, 0.15), Vector3(W, 0.06, 0.3), "tabua_escura", false, 1, Color.WHITE, n)
	# Teclas brancas e pretas.
	box(Vector3(0, 0.765, 0.18), Vector3(W - 0.12, 0.025, 0.15), "liso", false, 1, Color(0.75, 0.72, 0.62), n)
	var x := -W / 2.0 + 0.1
	var i := 0
	while x < W / 2.0 - 0.1:
		if i % 7 != 2 and i % 7 != 6:
			box(Vector3(x + 0.02, 0.785, 0.14), Vector3(0.013, 0.02, 0.09), "liso", false, 1, Color(0.04, 0.04, 0.04), n)
		x += 0.024
		i += 1
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * (W / 2.0 - 0.04), 0.35, 0.2), Vector3(0.06, 0.7, 0.06), "tabua_escura", false, 1, Color.WHITE, n)
	# Lençol cobrindo só a parte de cima e um lado, caindo até o chão.
	box(Vector3(0.1, H + 0.02, -0.05), Vector3(W + 0.06, 0.04, D - 0.04), "pano", false, 1, LENCOL, n)
	box(Vector3(0.1, H - 0.25, -D / 2.0 + 0.03), Vector3(W + 0.06, 0.55, 0.02), "pano", false, 1, LENCOL.darkened(0.08), n)
	var side := box(Vector3(W / 2.0 + 0.04, H / 2.0, -0.05), Vector3(0.02, H, D), "pano", false, 1, LENCOL.darkened(0.05), n)
	side.rotation.z = 0.04
	box(Vector3(0.3, H - 0.12, (D - 0.1) / 2.0 - 0.04), Vector3(0.7, 0.3, 0.02), "pano", false, 1, LENCOL, n)
	_solid(n, Vector3(0, H / 2.0, 0), Vector3(W, H, D))


## Espelho de pé oval (de chão, com cavalete), com um lençol jogado por cima de um canto.
## Oval + moldura dourada lê como espelho de longe (o retangular parecia uma porta).
func _covered_mirror(at: Vector3, yaw: float) -> void:
	var n := _node(at, yaw)
	var gold := Color(0.6, 0.48, 0.2)
	var wood := Tex.mat("tabua_escura")
	# Cavalete: dois pés com base e travessa.
	for sx in [-0.42, 0.42]:
		_bar(n, Vector3(sx, 0.0, 0.25), Vector3(sx, 1.25, 0.25), 0.025, wood)
		_bar(n, Vector3(sx, 0.02, 0.05), Vector3(sx, 0.02, 0.45), 0.025, wood)
	_bar(n, Vector3(-0.42, 0.25, 0.25), Vector3(0.42, 0.25, 0.25), 0.02, wood)
	# Espelho oval preso no meio dos pés, levemente inclinado.
	var fr := _node(Vector3(0, 0.95, 0.25), 0.0, n)
	fr.rotation.x = -0.12
	var rim := torus(fr, Vector3.ZERO, 0.34, 0.39, "metal", gold)
	rim.rotation.x = PI / 2.0
	rim.scale = Vector3(1.0, 1.0, 1.0)
	fr.scale = Vector3(1.0, 1.55, 1.0)
	var glass := cyl(fr, Vector3.ZERO, 0.345, 0.345, 0.01, "liso", Color(0.22, 0.26, 0.28), 16, 1.0, 0.1)
	glass.rotation.x = PI / 2.0
	# Reflexos (riscos claros na diagonal) e uma rachadura.
	for k in 2:
		var g := box(Vector3(-0.1 + k * 0.1, 0.05, 0.008), Vector3(0.03 - k * 0.012, 0.35, 0.002), "liso", false, 1, Color(0.55, 0.6, 0.6), fr)
		g.rotation.z = 0.6
	# Lençol caído por cima do canto de cima, pendurado de um lado.
	var sheet := box(Vector3(0.15, 0.3, 0.03), Vector3(0.45, 0.22, 0.02), "pano", false, 1, LENCOL, fr)
	sheet.rotation.z = -0.5
	box(Vector3(0.38, 0.4, 0.0), Vector3(0.22, 0.9, 0.02), "pano", false, 1, LENCOL.darkened(0.08), n)
	_solid(n, Vector3(0, 0.9, 0.25), Vector3(0.9, 1.8, 0.4))
