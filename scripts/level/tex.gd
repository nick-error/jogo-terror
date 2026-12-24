class_name Tex
## Materiais PS1. As texturas ficam em assets/tex/*.png, pintadas por tools/gen_tex.py.
## Tudo é cacheado: cada tipo de textura/material só é criado uma vez.

## Texturas com recorte (alpha) e com mistura (manchas coladas numa superfície).
const CUTOUT := ["milho", "folhas", "grade", "copa", "capim", "cabelo", "mortalha"]
const DECALS := ["sangue_0", "sangue_1", "sangue_2", "sujeira_0", "sujeira_1", "arrasto", "mao", "teia", "tapete", "altura", "garras"]

static var _tex_cache := {}
static var _mat_cache := {}
static var _shader: Shader = preload("res://shaders/ps1_world.gdshader")
static var _shader_cutout: Shader = preload("res://shaders/ps1_cutout.gdshader")
static var _shader_decal: Shader = preload("res://shaders/ps1_decal.gdshader")


## Material PS1 de um tipo de textura. `uv_scale` repete a textura (use o tamanho do objeto em metros).
static func mat(kind: String, uv_scale := Vector2.ONE, tint := Color.WHITE, emission := 0.0) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [kind, uv_scale, tint, emission]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = _shader_cutout if kind in CUTOUT else (_shader_decal if kind in DECALS else _shader)
	m.set_shader_parameter("albedo_tex", texture(kind))
	m.set_shader_parameter("uv_scale", uv_scale)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("emission", emission)
	_mat_cache[key] = m
	return m


static func texture(kind: String) -> Texture2D:
	if _tex_cache.has(kind):
		return _tex_cache[kind]
	var t: Texture2D
	match kind:
		"liso":
			t = _flat(Color.WHITE)
		"grade":
			t = _bars()
		_:
			var path := "res://assets/tex/%s.png" % kind
			if ResourceLoader.exists(path):
				t = load(path)
			else:
				push_warning("Textura que não existe: " + kind)
				t = _flat(Color.MAGENTA)
	_tex_cache[kind] = t
	return t


static func _flat(c: Color) -> ImageTexture:
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


static func _bars() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			if x % 16 < 3 or y % 32 < 3:
				img.set_pixel(x, y, Color(0.25, 0.15, 0.1).lerp(Color(0.4, 0.3, 0.25), randf()))
	return ImageTexture.create_from_image(img)
