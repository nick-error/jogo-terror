class_name Tex
## Gera texturas pequenas (64x64) por código e cria os materiais PS1.
## Tudo é cacheado: cada tipo de textura/material só é gerado uma vez.

const SIZE := 64

static var _tex_cache := {}
static var _mat_cache := {}
static var _shader: Shader = preload("res://shaders/ps1_world.gdshader")
static var _shader_cutout: Shader = preload("res://shaders/ps1_cutout.gdshader")


## Material PS1 de um tipo de textura. `uv_scale` repete a textura (use o tamanho do objeto em metros).
static func mat(kind: String, uv_scale := Vector2.ONE, tint := Color.WHITE, emission := 0.0) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [kind, uv_scale, tint, emission]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = _shader_cutout if kind in ["milho", "folhas", "grade"] else _shader
	m.set_shader_parameter("albedo_tex", texture(kind))
	m.set_shader_parameter("uv_scale", uv_scale)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("emission", emission)
	_mat_cache[key] = m
	return m


static func texture(kind: String) -> ImageTexture:
	if _tex_cache.has(kind):
		return _tex_cache[kind]
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = hash(kind)
	noise.frequency = 0.08
	match kind:
		"grama": _fill_noise(img, noise, Color(0.13, 0.17, 0.07), Color(0.24, 0.27, 0.1), 0.25)
		"terra": _fill_noise(img, noise, Color(0.17, 0.11, 0.06), Color(0.3, 0.2, 0.11), 0.2)
		"madeira": _planks(img, noise, Color(0.25, 0.16, 0.09), Color(0.36, 0.24, 0.13), 16)
		"tabua_escura": _planks(img, noise, Color(0.12, 0.08, 0.05), Color(0.2, 0.13, 0.08), 21)
		"parede": _fill_noise(img, noise, Color(0.55, 0.52, 0.45), Color(0.72, 0.7, 0.62), 0.15, true)
		"reboco_sujo": _fill_noise(img, noise, Color(0.3, 0.27, 0.22), Color(0.48, 0.44, 0.36), 0.2, true)
		"telha": _rows(img, noise, Color(0.3, 0.12, 0.07), Color(0.45, 0.2, 0.1), 8)
		"tijolo": _bricks(img, noise, Color(0.4, 0.17, 0.1), Color(0.5, 0.45, 0.4))
		"pedra": _fill_noise(img, noise, Color(0.25, 0.25, 0.24), Color(0.45, 0.44, 0.42), 0.3)
		"ferrugem": _fill_noise(img, noise, Color(0.22, 0.1, 0.05), Color(0.45, 0.25, 0.12), 0.35)
		"metal": _fill_noise(img, noise, Color(0.25, 0.27, 0.28), Color(0.4, 0.42, 0.42), 0.15)
		"pele": _fill_noise(img, noise, Color(0.14, 0.11, 0.08), Color(0.3, 0.25, 0.18), 0.45)
		"pano": _fill_noise(img, noise, Color(0.2, 0.2, 0.25), Color(0.3, 0.3, 0.35), 0.1)
		"palha": _rows(img, noise, Color(0.35, 0.3, 0.12), Color(0.55, 0.47, 0.22), 3)
		"chao_porao": _fill_noise(img, noise, Color(0.1, 0.09, 0.08), Color(0.2, 0.18, 0.15), 0.3)
		"lama": _fill_noise(img, noise, Color(0.1, 0.07, 0.04), Color(0.18, 0.13, 0.08), 0.25)
		"milho": _corn(img, noise)
		"folhas": _leaves(img, noise)
		"grade": _bars(img)
		"asfalto": _fill_noise(img, noise, Color(0.07, 0.07, 0.075), Color(0.16, 0.16, 0.16), 0.35)
		"liso": img.fill(Color.WHITE)
		"papel_parede": _wallpaper(img, noise)
		"piso_sujo": _dirty_floor(img, noise)
		"azulejo": _tiles(img, noise)
		_: img.fill(Color.MAGENTA)
	var t := ImageTexture.create_from_image(img)
	_tex_cache[kind] = t
	return t


# --- geradores ---------------------------------------------------------------

static func _fill_noise(img: Image, n: FastNoiseLite, a: Color, b: Color, grain: float, stains := false) -> void:
	for y in SIZE:
		for x in SIZE:
			var v := (n.get_noise_2d(x, y) + 1.0) * 0.5
			v += (randf() - 0.5) * grain # granulado de pixel
			var c := a.lerp(b, clampf(v, 0.0, 1.0))
			if stains and n.get_noise_2d(x * 0.5 + 100, y * 2.0) > 0.35:
				c = c.darkened(0.35) # manchas de umidade escorrendo
			img.set_pixel(x, y, c)


static func _planks(img: Image, n: FastNoiseLite, a: Color, b: Color, plank: int) -> void:
	for y in SIZE:
		for x in SIZE:
			var v := (n.get_noise_2d(x * 0.3, y * 3.0) + 1.0) * 0.5
			var c := a.lerp(b, v)
			if x % plank == 0:
				c = c.darkened(0.6) # vão entre tábuas
			img.set_pixel(x, y, c)


static func _rows(img: Image, n: FastNoiseLite, a: Color, b: Color, row: int) -> void:
	for y in SIZE:
		for x in SIZE:
			var v := (n.get_noise_2d(x * 2.0, y) + 1.0) * 0.5
			var c := a.lerp(b, v)
			if y % row == 0:
				c = c.darkened(0.5)
			img.set_pixel(x, y, c)


static func _bricks(img: Image, n: FastNoiseLite, a: Color, mortar: Color) -> void:
	for y in SIZE:
		for x in SIZE:
			var off := 8 if (y / 8) % 2 == 1 else 0
			var c := a.lerp(a.lightened(0.2), (n.get_noise_2d(x, y) + 1.0) * 0.5)
			if y % 8 == 0 or (x + off) % 16 == 0:
				c = mortar.darkened(0.3)
			img.set_pixel(x, y, c)


static func _corn(img: Image, n: FastNoiseLite) -> void:
	# Folhas verticais de milho com transparência (alpha recortado).
	img.fill(Color(0, 0, 0, 0))
	for x in SIZE:
		var h := int(SIZE * (0.55 + 0.45 * (n.get_noise_1d(x * 3.0) + 1.0) * 0.5))
		var leaf := (x % 7) < 3
		if not leaf and randf() > 0.3:
			continue
		for y in range(SIZE - h, SIZE):
			var c := Color(0.2, 0.25, 0.08).lerp(Color(0.4, 0.38, 0.15), float(y) / SIZE)
			img.set_pixel(x, y, c)


static func _leaves(img: Image, n: FastNoiseLite) -> void:
	img.fill(Color(0, 0, 0, 0))
	for y in SIZE:
		for x in SIZE:
			if n.get_noise_2d(x * 2.0, y * 2.0) > -0.1:
				img.set_pixel(x, y, Color(0.07, 0.12, 0.05).lerp(Color(0.15, 0.2, 0.08), randf()))


static func _bars(img: Image) -> void:
	img.fill(Color(0, 0, 0, 0))
	for y in SIZE:
		for x in SIZE:
			if x % 16 < 3 or y % 32 < 3:
				img.set_pixel(x, y, Color(0.25, 0.15, 0.1).lerp(Color(0.4, 0.3, 0.25), randf()))



## Papel de parede velho: listras verticais desbotadas com florzinha, manchas de
## umidade escorrendo e pedaços descascados mostrando o reboco.
static func _wallpaper(img: Image, n: FastNoiseLite) -> void:
	var a := Color(0.42, 0.36, 0.26)
	var b := Color(0.33, 0.27, 0.2)
	for y in SIZE:
		for x in SIZE:
			var c := a if (x / 4) % 2 == 0 else b
			if (x % 8 == 2) and (y % 8 == 3):
				c = Color(0.38, 0.2, 0.16)  # florzinha
			c = c.lerp(c.darkened(0.4), clampf(n.get_noise_2d(x * 0.6, y * 0.25) + 0.2, 0.0, 1.0))
			if n.get_noise_2d(x * 0.4 + 200, y * 1.6) > 0.32:
				c = c.darkened(0.45)  # escorrido de umidade
			if n.get_noise_2d(x * 1.5 + 500, y * 1.5 + 500) > 0.55:
				c = Color(0.5, 0.47, 0.4).lerp(Color(0.38, 0.35, 0.3), randf())  # descascado
			c = c.lerp(c.darkened(0.2), randf() * 0.25)
			img.set_pixel(x, y, c)


## Assoalho imundo: tábuas com sujeira acumulada nos cantos e manchas escuras.
static func _dirty_floor(img: Image, n: FastNoiseLite) -> void:
	for y in SIZE:
		for x in SIZE:
			var v := (n.get_noise_2d(x * 0.3, y * 3.0) + 1.0) * 0.5
			var c := Color(0.17, 0.11, 0.07).lerp(Color(0.28, 0.19, 0.11), v)
			if x % 16 == 0:
				c = c.darkened(0.65)
			var grime := n.get_noise_2d(x * 0.9 + 300, y * 0.9 + 300)
			if grime > 0.15:
				c = c.lerp(Color(0.08, 0.06, 0.04), clampf((grime - 0.15) * 2.5, 0.0, 0.8))
			c = c.lerp(c.darkened(0.3), randf() * 0.3)
			img.set_pixel(x, y, c)


## Azulejo branco encardido (cozinha/banheiro): rejunte preto e manchas amareladas.
static func _tiles(img: Image, n: FastNoiseLite) -> void:
	for y in SIZE:
		for x in SIZE:
			var c := Color(0.44, 0.43, 0.38)
			if x % 16 == 0 or y % 16 == 0:
				c = Color(0.12, 0.11, 0.09)
			var stain := n.get_noise_2d(x * 0.5, y * 0.5)
			if stain > 0.0:
				c = c.lerp(Color(0.35, 0.3, 0.18), clampf(stain * 1.6, 0.0, 0.75))
			c = c.lerp(c.darkened(0.25), randf() * 0.3)
			img.set_pixel(x, y, c)
