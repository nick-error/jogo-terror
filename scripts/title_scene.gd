class_name TitleScene
extends Node3D
## Fundo do menu principal: a casa sede à noite, vista pela câmera de quem chegou,
## com o Corpo-Seco parado na varanda. De tempos em tempos a imagem "pula" e ele
## aparece em outro lugar, cada vez mais perto. Nada aqui é jogável.

var cam: Camera3D
var enemy: CorpoSeco
var _t := 0.0
var _next_jump := 7.0
var _spot := 0
## Lugares onde ele aparece, do mais longe ao mais perto da câmera.
var spots := [
	Vector3(1.6, 0.0, -13.4), Vector3(3.6, 0.0, -12.0), Vector3(0.6, 0.0, -10.5), Vector3(-0.6, 0.0, -8.6),
]


func build() -> void:
	var sitio := SitioBuilder.new()
	add_child(sitio)
	sitio.build(false)

	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 120.0
	add_child(cam)
	# Câmera à esquerda, mirando à esquerda da porta: a casa e ele ficam no lado
	# direito da tela, e o lado esquerdo (escuro) fica para o texto do menu.
	cam.position = Vector3(-1.0, 1.5, -5.0)
	cam.look_at(Vector3(-4.1, 1.6, -14.5))  # ~18° à esquerda da porta
	cam.current = true
	# Lanterna "na mão" de quem filma.
	var torch := SpotLight3D.new()
	torch.spot_range = 22.0
	torch.spot_angle = 22.0
	torch.light_energy = 2.0
	torch.light_color = Color(1.0, 0.92, 0.75)
	torch.shadow_enabled = true
	torch.position = Vector3(0.2, -0.15, 0)
	cam.add_child(torch)

	enemy = CorpoSeco.new()
	add_child(enemy)
	enemy.stop()
	_place(0)


func _place(i: int) -> void:
	_spot = i
	enemy.global_position = spots[i]
	var to_cam := cam.global_position - enemy.global_position
	enemy.rotation.y = atan2(-to_cam.x, -to_cam.z)  # vira o rosto para a câmera


func _process(delta: float) -> void:
	_t += delta
	# Respiração lenta da câmera na mão (sem balanço de passos).
	cam.rotation.z = sin(_t * 0.7) * 0.01
	cam.position.y = 1.45 + sin(_t * 0.9) * 0.015
	_next_jump -= delta
	if _next_jump <= 0.0:
		_next_jump = randf_range(5.0, 9.0)
		# Some por um instante e volta num ponto mais perto (depois recomeça).
		enemy.visible = false
		await get_tree().create_timer(0.25).timeout
		if not is_inside_tree():
			return
		_place((_spot + 1) % spots.size())
		enemy.visible = true
