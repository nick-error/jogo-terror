class_name CorpoSeco
extends CharacterBody3D
## O Corpo-Seco. Invencível. Patrulha, ouve barulho, vê em cone e caça.
##
## Máquina de estados:
##   PATROL      → anda entre pontos fixos do sítio
##   INVESTIGATE → ouviu algo; vai até o ponto do barulho
##   CHASE       → te viu; corre atrás (segue a última posição vista)
##   SEARCH      → perdeu você; entra no cômodo onde te viu e vasculha (3 pontos, parando
##                 e olhando); com 20% de chance abre UM esconderijo desse cômodo
##   STUNNED     → levou tiro; caído por 3,5 s, depois volta mais agressivo
##   DRAG        → te pegou (o main.gd cuida da sequência de captura)
##   LURK        → tocaia: parado e calado no escuro, esperando você passar
## A próxima parada da patrulha quem escolhe é o Diretor (diretor.gd).

enum S { PATROL, INVESTIGATE, CHASE, SEARCH, STUNNED, DRAG, IDLE, VENT, ROOM, TASK, LURK }

const GRAVITY := 18.0
const STUN_TIME := 3.5
const CATCH_DIST := 1.35
const FOV_DOT := 0.34       # cos(~70°) → cone de ~140° (visão periférica generosa)
const EYE_H := 2.1
## Modelo construído com ~2 m; em escala fica ~2,4 m (pedido: mais alto). A colisão
## continua com 2 m para passar nas portas (vãos de 2,4 m).
const MODEL_SCALE := 1.2
## Altura da cápsula em pé. 1,85 (e não 2,0) para caber na jaula da noite 1 (teto de barras a
## 2 m) e nos vãos baixos; o modelo de 2,4 m se curva sozinho embaixo de teto baixo (_stoop).
const STAND_H := 1.85
## Perdeu o jogador e ele sumiu num esconderijo sem ser visto: chance de abrir UM
## esconderijo perto de onde o viu por último.
var peek_chance := 0.2  ## chance de abrir 1 esconderijo do cômodo ao vasculhar (var p/ testes)

var state: S = S.IDLE
var diretor: Diretor
## Para o áudio e a tela: está de tocaia (calado) / o quanto já percebeu você (0..1).
var lurking: bool:
	get: return state == S.LURK
var notice := 0.0
var player: Player
var patrol_points: Array[Vector3] = []
var agent: NavigationAgent3D

var _target := Vector3.ZERO
var _last_seen_pos := Vector3.ZERO
var _last_seen_t := -100.0
var _last_seen_out_t := -100.0  ## última vez que te viu FORA de um duto
var _timer := 0.0
## Depois de acertar um golpe ele fica parado um instante (recuperando o braço):
## é a janela para o jogador fugir ou se esconder.
const ATTACK_TIME := 1.5
var _attack_t := 0.0
## Rodada 19b: alcançou o cachorro solto. Para, dá o golpe e fica curvado olhando o corpo
## uns segundos antes de vasculhar o cômodo (se te vir no meio disso, te caça).
const PREY_STARE := 3.5
var _prey_t := 0.0
var _prey_pos := Vector3.ZERO
var _search_center := Vector3.ZERO
var _vision_cd := 0.0
var _groan_cd := 10.0
var _time := 0.0
var _voice: AudioStreamPlayer3D
var _steps: AudioStreamPlayer3D
## Volume dos passos dele: dá para ouvi-lo andando pela casa (pedido do Nick, 22/12).
const STEP_DB := 6.0
var _muffle_t := 0.0
var _step_acc := 0.0
var _stuck_t := 0.0

# Partes do modelo para animação procedural.
var model: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var head_n: Node3D


func _ready() -> void:
	collision_layer = 16  # camada 5: o tiro do jogador acerta isso
	collision_mask = 1
	wall_min_slide_angle = 0.0  # desliza sempre: com o padrão (15°) ele para de cara na quina
	add_to_group("corpo_seco")  # as portas (Door) procuram ele por aqui
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	# Menor que o raio do navmesh (0,25): o caminho passa a 25 cm do batente, e com 28 cm ele
	# batia de frente na quina da porta e ficava preso.
	cap.radius = 0.22
	cap.height = STAND_H
	cs.shape = cap
	cs.position.y = STAND_H / 2.0
	add_child(cs)
	_col = cs

	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.8
	agent.radius = 0.4
	agent.height = 2.0
	add_child(agent)
	# Links de navegação (porta do quarto pregado, jaula da noite 1): ao chegar na entrada
	# do link ele atravessa RETO até a saída. Antes o caminho era recalculado do meio do
	# vão (fora do navmesh), voltava para a entrada do link e ele ficava indo e voltando.
	agent.link_reached.connect(func(details: Dictionary):
		_link_exit = details.get("link_exit_position", Vector3.INF)
		_link_t = 3.0)
	agent.path_changed.connect(func(): _wp = 1)

	_voice = AudioStreamPlayer3D.new()
	_voice.position.y = 2.0
	_voice.max_distance = 30.0
	_voice.unit_size = 5.0
	add_child(_voice)
	_steps = AudioStreamPlayer3D.new()
	_steps.max_distance = 34.0
	_steps.unit_size = 6.0
	_steps.volume_db = STEP_DB
	add_child(_steps)

	_build_model()
	Game.noise_emitted.connect(_on_noise)


# --- modelo ----------------------------------------------------------------------
# O homem que a terra cuspiu: cadáver seco, couro grudado no osso, enterrado de mortalha.
# Alto e corcunda, costelas marcadas, barriga funda, braços compridos demais com garras,
# cabelo e unhas que continuaram crescendo. A silhueta (cabelo caído + mortalha em farrapos +
# mãos na altura do joelho) é para ser reconhecida de longe, mesmo sem ver o rosto.
#
# Rodada visual: o corpo é feito de malhas contínuas (Loft.tube) no lugar de caixas e
# esferas empilhadas, e o rosto é uma textura PINTADA projetada de frente, como nos vilões
# de PS1. Os pivôs (torso, head_n, jaw, leg_*, knee_*, arm_*, elbow_*) são os mesmos.

var hips: Node3D
var torso: Node3D
var jaw: Node3D
var jaw_bone: Node3D
var knee_l: Node3D
var knee_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var hand_l: Node3D
var hand_r: Node3D
var hair: Node3D
var shroud: Node3D
var _fingers: Array[Node3D] = []
var _m_skin: Material
var _m_bone: Material
var _m_dark: Material
var _m_dirt: Material


func _build_model() -> void:
	model = Node3D.new()
	add_child(model)
	_m_skin = Tex.mat("pele", Vector2(2, 2), Color(1.02, 1.0, 0.95))
	_m_bone = Tex.mat("pele", Vector2(1, 1), Color(1.3, 1.25, 1.12))
	_m_dark = Tex.mat("liso", Vector2.ONE, Color(0.02, 0.012, 0.01))
	_m_dirt = Tex.mat("terra", Vector2(2, 1), Color(0.95, 0.85, 0.75))

	# Bacia.
	hips = Node3D.new()
	hips.position.y = 1.0
	model.add_child(hips)
	Loft.add(hips, Loft.tube([[Vector3(0, -0.11, 0), 0.05, 0.05, 0.5], [Vector3(0, -0.06, 0), 0.14, 0.085, 0.7],
		[Vector3(0, 0.02, 0), 0.155, 0.09], [Vector3(0, 0.09, 0), 0.10, 0.07, 0.8]], 9), _m_skin)
	# Tronco: pivô na cintura, inclinado para frente (corcunda). Um tubo só, da barriga funda
	# ao pescoço; cada costela é um anel saltado e claro, com o vão entre elas fundo e escuro.
	torso = Node3D.new()
	torso.rotation.x = -0.38
	hips.add_child(torso)
	var rings := [[Vector3(0, 0.0, 0.01), 0.10, 0.07, 0.75], [Vector3(0, 0.10, 0.03), 0.075, 0.05, 0.6], [Vector3(0, 0.20, 0.03), 0.082, 0.055, 0.6]]
	for k in 6:
		var y := 0.27 + k * 0.052
		var wd := lerpf(0.125, 0.172, minf(k / 3.0, 1.0)) - maxf(k - 4, 0) * 0.012
		var dp := lerpf(0.085, 0.112, minf(k / 3.0, 1.0)) - maxf(k - 4, 0) * 0.012
		rings.append([Vector3(0, y, 0.012), wd * 0.93, dp * 0.9, 0.42])          # vão
		rings.append([Vector3(0, y + 0.018, 0.010), wd * 1.02, dp * 1.03, 1.1])  # costela
		rings.append([Vector3(0, y + 0.032, 0.010), wd * 1.01, dp * 1.01, 1.0])
	rings.append([Vector3(0, 0.60, 0.012), 0.175, 0.075, 0.75])
	rings.append([Vector3(0, 0.645, 0.01), 0.19, 0.062, 1.0])     # clavícula/ombros
	rings.append([Vector3(0, 0.675, 0.0), 0.075, 0.055, 0.6])
	rings.append([Vector3(0, 0.74, -0.03), 0.045, 0.048, 0.8])   # pescoço de tendão
	rings.append([Vector3(0, 0.80, -0.055), 0.05, 0.05, 0.5])
	Loft.add(torso, Loft.tube(rings, 12, Vector2(3, 3)), _m_skin)
	for k in 9:  # espinha furando o couro
		_ball(torso, Vector3(0, 0.10 + k * 0.065, 0.075 + sin(k / 8.0 * PI) * 0.045), Vector3(0.034, 0.036, 0.04), _m_bone)
	for sx in [-1.0, 1.0]:  # clavículas e escápulas
		_seg(torso, Vector3(sx * 0.02, 0.625, -0.07), Vector3(sx * 0.18, 0.66, -0.03), 0.013, 0.012, _m_bone)
		var sc := _ball(torso, Vector3(sx * 0.10, 0.50, 0.105), Vector3(0.10, 0.17, 0.05), _m_bone)
		sc.rotation.z = sx * 0.3

	_build_shroud()
	_build_head()

	leg_l = _leg(hips, -0.1)
	leg_r = _leg(hips, 0.1)
	knee_l = leg_l.get_node("joelho")
	knee_r = leg_r.get_node("joelho")
	arm_l = _arm(-1.0)
	arm_r = _arm(1.0)
	elbow_l = arm_l.get_node("cotovelo")
	elbow_r = arm_r.get_node("cotovelo")
	hand_l = elbow_l.get_node("mao")
	hand_r = elbow_r.get_node("mao")
	model.scale = Vector3.ONE * MODEL_SCALE


## Mortalha: pano de enterro aberto na frente (costelas à mostra), com a barra em farrapos.
## Duas peças: o manto preso nos ombros e a saia presa no quadril (cada uma balança só).
func _build_shroud() -> void:
	var cloth := Tex.mat("mortalha", Vector2.ONE, Color(0.72, 0.72, 0.70))
	shroud = Node3D.new()
	shroud.position = Vector3(0, 0.66, 0.02)
	torso.add_child(shroud)
	Loft.add(shroud, Loft.tube([
		[Vector3(0, 0.035, -0.005), 0.10, 0.07, 0.8], [Vector3(0, 0.0, 0.0), 0.225, 0.095], [Vector3(0, -0.10, 0.01), 0.232, 0.135],
		[Vector3(0, -0.32, 0.02), 0.215, 0.155, 0.9], [Vector3(0, -0.60, 0.05), 0.25, 0.185, 0.75], [Vector3(0, -0.86, 0.10), 0.30, 0.22, 0.55]],
		14, Vector2(1, 1), 0.70, Vector3.ZERO, -1.0, 0.22), cloth)
	var skirt := Node3D.new()
	skirt.name = "saia"
	hips.add_child(skirt)
	Loft.add(skirt, Loft.tube([
		[Vector3(0, 0.08, 0), 0.13, 0.095, 0.7], [Vector3(0, 0.0, 0), 0.18, 0.125], [Vector3(0, -0.25, 0), 0.20, 0.155, 0.85], [Vector3(0, -0.62, 0.01), 0.25, 0.21, 0.6]],
		14, Vector2(1, 1), 0.999, Vector3.ZERO, -1.0, 0.24), cloth)
	# Corda do enterro amarrada na cintura, com a ponta solta.
	var rope := Tex.mat("palha", Vector2(6, 1), Color(0.6, 0.5, 0.4))
	Loft.add(hips, Loft.tube([[Vector3(0, 0.035, 0), 0.165, 0.112], [Vector3(0, 0.05, 0), 0.175, 0.12], [Vector3(0, 0.065, 0), 0.16, 0.108]], 10), rope)
	_seg(hips, Vector3(0.06, 0.04, -0.115), Vector3(0.075, -0.28, -0.15), 0.011, 0.009, rope)


func _build_head() -> void:
	head_n = Node3D.new()
	head_n.position = Vector3(0, 0.8, -0.06)
	torso.add_child(head_n)
	# Caveira alongada num tubo só; a textura "corpo_rosto" é projetada de frente
	# (largura 0,25; do queixo -0,115 à testa, altura 0,36).
	var front := Vector3(0.245, -0.125, 0.375)
	Loft.add(head_n, Loft.tube([
		[Vector3(0, -0.115, -0.058), 0.012, 0.012, 0.8], [Vector3(0, -0.105, -0.055), 0.048, 0.042],
		[Vector3(0, -0.06, -0.045), 0.064, 0.066, 0.95], [Vector3(0, -0.015, -0.03), 0.072, 0.080],
		[Vector3(0, 0.030, -0.018), 0.092, 0.098], [Vector3(0, 0.065, -0.010), 0.098, 0.098, 0.95],
		[Vector3(0, 0.095, -0.006), 0.093, 0.098], [Vector3(0, 0.125, -0.004), 0.102, 0.114],
		[Vector3(0, 0.175, 0.002), 0.100, 0.115], [Vector3(0, 0.215, 0.006), 0.080, 0.095], [Vector3(0, 0.243, 0.008), 0.045, 0.055], [Vector3(0, 0.252, 0.008), 0.008, 0.010]],
		12, Vector2.ONE, 1.0, front), Tex.mat("corpo_rosto", Vector2.ONE, Color(0.98, 0.97, 0.93)))
	for sx in [-1.0, 1.0]:
		# Maçã do rosto e osso da sobrancelha saltados: sombra de verdade em volta do olho.
		var ch := _ball(head_n, Vector3(sx * 0.062, 0.032, -0.093), Vector3(0.050, 0.026, 0.036), _m_bone)
		ch.rotation.z = sx * 0.45
		var br := _ball(head_n, Vector3(sx * 0.044, 0.121, -0.103), Vector3(0.074, 0.021, 0.034), _m_bone)
		br.rotation.z = sx * -0.22
		_ball(head_n, Vector3(sx * 0.041, 0.079, -0.094), Vector3(0.056, 0.052, 0.026), _m_dark)  # órbita
		# Olho aceso no fundo da órbita: ponto quente sem sombreamento (aparece no breu) e um
		# halo redondo virado para a câmera, para a brasa sobreviver ao filtro VHS de longe.
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color(1.0, 0.88, 0.5)
		_ball(head_n, Vector3(sx * 0.041, 0.079, -0.109), Vector3(0.021, 0.021, 0.012), glow)
		var q := QuadMesh.new()
		q.size = Vector2(0.17, 0.17)
		var h := Loft.add(head_n, q, _eye_halo(), Vector3(sx * 0.041, 0.079, -0.125))
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halos.append(h)
	# Mandíbula solta (pivô perto da orelha): abre além do normal, com a boca preta e os
	# dentes de baixo. Fechada, encaixa na boca pintada.
	jaw = Node3D.new()
	jaw.position = Vector3(0, -0.005, -0.03)
	head_n.add_child(jaw)
	# `jaw.rotation.x` diz quanto a boca está aberta (0..0,75); quem gira de fato é a peça de
	# dentro, para baixo e para trás, como uma mandíbula (_animate_details).
	jaw_bone = Node3D.new()
	jaw.add_child(jaw_bone)
	Loft.add(jaw_bone, Loft.tube([[Vector3(0, -0.128, -0.045), 0.010, 0.010, 0.7], [Vector3(0, -0.120, -0.045), 0.046, 0.040, 0.9],
		[Vector3(0, -0.090, -0.036), 0.061, 0.056], [Vector3(0, -0.074, -0.032), 0.063, 0.058, 0.8]], 10, Vector2(1, 1)), _m_skin)
	Loft.add(jaw_bone, Loft.tube([[Vector3(0, -0.075, -0.034), 0.056, 0.054], [Vector3(0, -0.0735, -0.034), 0.055, 0.053]], 10), _m_dark)
	var throat := Loft.add(head_n, Loft.tube([[Vector3(0, -0.175, -0.030), 0.044, 0.040], [Vector3(0, -0.105, -0.047), 0.056, 0.058], [Vector3(0, -0.060, -0.047), 0.060, 0.070], [Vector3(0, -0.028, -0.045), 0.046, 0.070], [Vector3(0, -0.020, -0.045), 0.02, 0.05]], 10), _m_dark)
	throat.name = "garganta"
	throat.visible = false  # só aparece com a boca aberta (_animate)
	var teeth := Tex.mat("liso", Vector2.ONE, Color(0.52, 0.44, 0.26))
	for k in 7:
		if k == 2:
			continue
		var a := (k - 3) * 0.33
		var ln := 0.022 + (k * 7 % 3) * 0.006
		_seg(jaw_bone, Vector3(sin(a) * 0.052, -0.078, -0.034 - cos(a) * 0.050), Vector3(sin(a) * 0.050, -0.078 + ln, -0.034 - cos(a) * 0.051), 0.0055, 0.002, teeth)
	# Cabelo que continuou crescendo: cortina de mechas até o peito, aberta no rosto, e uma
	# mecha solta caindo na frente.
	hair = Node3D.new()
	hair.position = Vector3(0, 0.2, 0.01)
	head_n.add_child(hair)
	var hm := Tex.mat("cabelo", Vector2(2, 1), Color(0.75, 0.68, 0.6))
	Loft.add(hair, Loft.tube([[Vector3(0, 0.062, 0), 0.012, 0.012, 0.6], [Vector3(0, 0.046, -0.004), 0.068, 0.085], [Vector3(0, 0.0, 0.0), 0.108, 0.122],
		[Vector3(0, -0.16, 0.008), 0.118, 0.115, 0.8], [Vector3(0, -0.42, 0.04), 0.135, 0.12, 0.6], [Vector3(0, -0.62, 0.05), 0.12, 0.10, 0.4]],
		14, Vector2(1, 1), 0.74), hm)
	Loft.add(hair, Loft.tube([[Vector3(0, 0.057, 0), 0.03, 0.03], [Vector3(0, 0.02, 0), 0.10, 0.118], [Vector3(0.0, -0.10, -0.008), 0.106, 0.128, 0.8], [Vector3(0.0, -0.34, -0.02), 0.10, 0.13, 0.5]],
		4, Vector2(0.4, 1), 0.10), hm).rotation.y = -0.62


## Halo redondo em volta do olho (aditivo, sempre virado para a câmera).
static var _halo_mat: StandardMaterial3D
var _halos: Array[MeshInstance3D] = []

func _eye_halo() -> Material:
	if _halo_mat:
		return _halo_mat
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.62, 0.2, 0.85), Color(0.7, 0.28, 0.05, 0.28), Color(0.3, 0.08, 0.0, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.disable_fog = true
	m.albedo_texture = t
	_halo_mat = m
	return m


func _leg(parent: Node3D, x: float) -> Node3D:
	var hip := Node3D.new()
	hip.position = Vector3(x, -0.04, 0)
	parent.add_child(hip)
	Loft.add(hip, Loft.tube([[Vector3(0, 0.03, 0), 0.05, 0.05, 0.6], [Vector3(0, -0.06, 0), 0.062, 0.064, 0.8], [Vector3(0, -0.24, 0.004), 0.043, 0.046, 0.9],
		[Vector3(0, -0.41, 0), 0.036, 0.038, 0.8], [Vector3(0, -0.47, -0.004), 0.049, 0.053]], 8), _m_skin)
	var knee := Node3D.new()
	knee.name = "joelho"
	knee.position = Vector3(0, -0.47, 0)
	hip.add_child(knee)
	Loft.add(knee, Loft.tube([[Vector3(0, 0.03, -0.004), 0.043, 0.045], [Vector3(0, -0.04, -0.004), 0.045, 0.047], [Vector3(0, -0.10, 0.004), 0.033, 0.040, 0.85],
		[Vector3(0, -0.20, 0.010), 0.035, 0.045, 0.85], [Vector3(0, -0.38, 0.004), 0.023, 0.027, 0.7], [Vector3(0, -0.44, 0), 0.032, 0.036, 0.8]], 8), _m_skin)
	# Terra da cova da canela para baixo, pé descalço comprido com os dedos separados.
	Loft.add(knee, Loft.tube([[Vector3(0, -0.27, 0.007), 0.034, 0.040, 0.8], [Vector3(0, -0.40, 0.004), 0.029, 0.033, 0.7], [Vector3(0, -0.455, 0), 0.038, 0.042, 0.6]], 7, Vector2(1, 0.5)), _m_dirt)
	Loft.add(knee, Loft.tube([[Vector3(0, -0.462, 0.055), 0.022, 0.018, 0.6], [Vector3(0, -0.452, 0.01), 0.034, 0.036, 0.8], [Vector3(0, -0.468, -0.08), 0.038, 0.022], [Vector3(0, -0.478, -0.14), 0.040, 0.013]], 7), _m_dirt)
	for k in 4:
		var tx := -0.029 + k * 0.019
		_seg(knee, Vector3(tx, -0.477, -0.135), Vector3(tx * 1.25, -0.483, -0.195 + absf(k - 1.0) * 0.008), 0.010, 0.006, _m_skin)
	return hip


func _arm(side: float) -> Node3D:
	var sh := Node3D.new()
	sh.position = Vector3(side * 0.21, 0.6, -0.02)
	torso.add_child(sh)
	Loft.add(sh, Loft.tube([[Vector3(-side * 0.03, 0.045, 0), 0.03, 0.03, 0.8], [Vector3(0, 0.02, 0), 0.047, 0.045], [Vector3(0, -0.07, 0), 0.040, 0.040, 0.85],
		[Vector3(0, -0.22, 0.004), 0.031, 0.033, 0.85], [Vector3(0, -0.40, 0), 0.025, 0.027, 0.75], [Vector3(0, -0.46, 0.006), 0.036, 0.038]], 7), _m_skin)
	var el := Node3D.new()
	el.name = "cotovelo"
	el.position = Vector3(0, -0.46, 0)
	el.rotation.x = 0.3
	sh.add_child(el)
	Loft.add(el, Loft.tube([[Vector3(0, 0.02, 0.006), 0.031, 0.033], [Vector3(0, -0.06, 0), 0.030, 0.034, 0.9], [Vector3(0, -0.20, 0), 0.025, 0.029, 0.85],
		[Vector3(0, -0.40, 0), 0.017, 0.020, 0.75], [Vector3(0, -0.45, 0), 0.024, 0.020]], 7), _m_skin)
	# Mão ossuda, com 4 dedos e polegar em duas falanges e unhas compridas.
	var hand := Node3D.new()
	hand.name = "mao"
	hand.position = Vector3(0, -0.45, 0)
	el.add_child(hand)
	Loft.add(hand, Loft.tube([[Vector3(0, 0.01, 0), 0.022, 0.017], [Vector3(0, -0.045, -0.003), 0.036, 0.015], [Vector3(0, -0.085, -0.004), 0.037, 0.012, 0.8]], 7), _m_skin)
	var nail := Tex.mat("liso", Vector2.ONE, Color(0.16, 0.12, 0.075))
	for k in 5:
		var thumb := k == 4
		var f := Node3D.new()
		f.name = "dedo%d" % k
		f.position = Vector3(-side * 0.036, -0.03, -0.005) if thumb else Vector3(-0.030 + k * 0.020, -0.082, -0.004)
		f.rotation = Vector3(0.25, 0, -side * 0.75) if thumb else Vector3(0.22, 0, (k - 1.5) * 0.10)
		hand.add_child(f)
		var l1 := 0.05 if thumb else 0.075 - absf(k - 1.3) * 0.006
		_seg(f, Vector3.ZERO, Vector3(0, -l1, 0), 0.0095, 0.0075, _m_skin)
		var tip := Node3D.new()
		tip.position.y = -l1
		tip.rotation.x = 0.4
		f.add_child(tip)
		_ball(tip, Vector3.ZERO, Vector3(0.021, 0.021, 0.021), _m_bone)
		_seg(tip, Vector3.ZERO, Vector3(0, -l1 * 0.8, 0), 0.0075, 0.0055, _m_skin)
		_seg(tip, Vector3(0, -l1 * 0.75, 0), Vector3(0, -l1 * 0.8 - 0.042, -0.010), 0.0058, 0.001, nail)
		f.set_meta("rest", f.rotation.x)
		f.set_meta("tip", tip)
		_fingers.append(f)
	return sh


## Cilindro afinando de `a` até `b`.
func _seg(parent: Node3D, a: Vector3, b: Vector3, r_a: float, r_b: float, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_b
	cm.bottom_radius = r_a
	cm.height = maxf(a.distance_to(b), 0.001)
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
	elif dir.y < 0.0:
		mi.basis = Basis(Vector3.RIGHT, PI)
	return mi


## Esfera esticada (tamanho total em cada eixo).
func _ball(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 7
	sm.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.scale = size
	mi.position = pos
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


# --- API ---------------------------------------------------------------------------

func setup(p: Player, points: Array[Vector3]) -> void:
	player = p
	patrol_points = points


func reset_to(pos: Vector3) -> void:
	_prey_t = 0.0
	notice = 0.0
	_door_hold = 0.0
	_lurk_next = false
	global_position = pos
	velocity = Vector3.ZERO
	_link_exit = Vector3.INF
	_repath_t = 0.0
	_set_crawl(false)
	_vent = null
	_vent_transit = {}
	_vent_wait = 0.0
	_squeezing = false
	_col.disabled = false
	_peek_rolled = false
	_search_stops.clear()
	model.rotation = Vector3.ZERO
	_attack_t = 0.0
	_set_state(S.PATROL)


var _stun_pos := Vector3.ZERO


func stop() -> void:
	_set_state(S.IDLE)


func stun() -> void:
	if state == S.STUNNED or state == S.DRAG:
		return
	if _squeezing:
		# Levou tiro no meio da animação de entrar/sair do duto: cancela a animação e
		# cai do lado do cômodo (senão ele levantava com a pose de rastejar pela metade).
		_squeezing = false
		_col.disabled = false
		global_position = (_vent_exit.room if _vent_inside else _vent_grate.room)
		_vent = null
		_vent_exit = {}
		_vent_inside = false
		_vent_transit = {}
		_set_crawl(false)
	_set_state(S.STUNNED)
	_attack_t = 0.0
	_door_hold = 0.0
	notice = 0.0
	# Ele cai sem ver mais nada: ao levantar, vai para onde você ESTAVA na hora do tiro (antes
	# levantava sabendo onde você está e a bala rara não comprava fuga nenhuma).
	if player:
		_stun_pos = player.global_position
	_timer = STUN_TIME
	_say_groan(1.4)


# --- lógica --------------------------------------------------------------------------

func _set_state(s: S) -> void:
	if state == S.SEARCH and model.position.y < 0.0 and not _crawling:
		model.position.y = 0.0  # saiu no meio do "olhar embaixo da mesa"
	if s != S.CHASE:
		_drop_table()
	state = s
	_stuck_t = 0.0
	match s:
		S.PATROL:
			_pick_patrol()
		S.SEARCH:
			_timer = SEARCH_TIME
			_plan_search()


## Agressividade que conta nas contas dele. Tem teto: cada tiro e cada captura somam 1, e sem
## limite quem joga mal acabava com um monstro que ouve a casa inteira (bola de neve).
const RAIVA_MAX := 6

func raiva() -> int:
	return mini(Game.aggression, RAIVA_MAX)


func _speed() -> float:
	var a := raiva()
	match state:
		S.PATROL, S.ROOM: return 1.5 + a * 0.1
		S.TASK: return 1.7 + a * 0.1
		S.INVESTIGATE: return 3.4 + a * 0.2  # grita e vem correndo
		S.SEARCH: return 1.9 + a * 0.15
		# Um pouco mais lento que você correndo (Nick, 22/12: na mesma velocidade fugir era
		# difícil demais). Correndo você abre distância, mas o fôlego acaba.
		S.CHASE, S.VENT: return Player.RUN * CHASE_K
	return 0.0


func _hearing() -> float:
	var h := 1.0 + raiva() * 0.15
	# Alerta (indo ver um barulho ou vasculhando): ouvido bem mais fino. Assim ele pega
	# o barulho seguinte (você correndo para o armário) e vai até ELE, não só ao primeiro.
	if state in [S.INVESTIGATE, S.SEARCH]:
		h *= ALERT_HEARING
	# Mexendo na caldeira (barulho de ferro, fogo): ouve a metade.
	if state == S.TASK and _task == "caldeira" and _task_arrived:
		h *= 0.5
	return h


## Rodada 13/14 (Nick): ele GRITA (sempre alto) quando te vê/persegue e quando corre para um
## barulho ALTO de verdade: latido do cachorro ou tiro. Barulhos comuns (passos, gaveta,
## porta, quadro de luz) só fazem ele ir ver, em silêncio. Enquanto corre para um barulho
## alto, grita de novo de tempos em tempos.
const ALERT_HEARING := 2.5  ## multiplicador de audição quando já está alerta
const SEARCH_TIME := 16.0   ## vasculha o cômodo do último barulho/visão por 15 s (Nick)
var _heard_t := -100.0      ## quando ouviu o último barulho que foi investigar
const LOUD_NOISE := 40.0  ## raio a partir do qual o barulho faz ele gritar (latido 40, tiro 60)
var _hear_cd := 0.0
var _loud_hunt := false  ## a investigação atual veio de um barulho alto (continua gritando)

func _hear_scream() -> void:
	_scream_tick()
	_hear_cd = randf_range(4.5, 6.5)
	Game.alarm_until_ms = Time.get_ticks_msec() + 2600


## Algo chamou a atenção dele (ex.: a luz da casa apagou): vai até lá ver.
func investigate(pos: Vector3, scream := false) -> void:
	if state in [S.CHASE, S.STUNNED, S.DRAG, S.IDLE, S.VENT]:
		return
	_target = pos
	_heard_t = _time
	var was := state
	_set_state(S.INVESTIGATE)
	_target = pos
	_loud_hunt = scream or (was == S.INVESTIGATE and _loud_hunt)
	if scream and (was != S.INVESTIGATE or _hear_cd <= 0.0):
		_hear_scream()


func _on_noise(pos: Vector3, radius: float) -> void:
	if state in [S.STUNNED, S.DRAG, S.IDLE, S.VENT]:
		return
	var cb := get_tree().get_first_node_in_group("cativeiros")
	if cb and cb.in_locked_porao(pos):
		return  # rodada 18: jaula ainda trancada, ele não ouve nada de lá
	var d := global_position.distance_to(pos)
	if d > radius * _hearing():
		return
	if state == S.CHASE:
		# Durante a caça, barulho alto atualiza onde ele acha que você está.
		if radius >= 10.0:
			_last_seen_pos = pos
		return
	_target = pos
	_heard_t = _time
	var was := state
	_set_state(S.INVESTIGATE)
	_target = pos
	var loud := radius >= LOUD_NOISE
	_loud_hunt = loud or (was == S.INVESTIGATE and _loud_hunt)
	if loud and (was != S.INVESTIGATE or _hear_cd <= 0.0):
		_hear_scream()


## DEV: congelado pela tecla F9 (só para testes; não ouve, não vê, não anda).
var frozen := false

func _physics_process(delta: float) -> void:
	if frozen:
		return
	_time += delta
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	if state == S.IDLE or state == S.DRAG or player == null:
		# Na cena da captura (main._capture_scene) ele anda reto puxando você.
		var fwd := -global_basis.z * (drag_speed if state == S.DRAG else 0.0)
		velocity.x = fwd.x
		velocity.z = fwd.z
		move_and_slide()
		_animate(delta, fwd.length())
		return

	if state == S.STUNNED:
		_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		# Caído para trás e tremendo.
		model.rotation.x = lerpf(model.rotation.x, -1.4, delta * 8.0)
		model.rotation.z = sin(_time * 40.0) * 0.03
		if _timer <= 0.0:
			# Volta para a pose certa (em pé, ou deitado se estiver dentro do duto):
			# _set_crawl refaz rotação, altura, escala do modelo e o colisor.
			model.rotation = Vector3.ZERO
			_set_crawl(_crawling)
			Game.aggression += 1  # levantou com raiva
			_last_seen_pos = _stun_pos
			_last_seen_t = _time - SEEN_LIVE
			_set_state(S.VENT if _vent != null else S.CHASE)
			_roar()
		return

	_vision_cd -= delta
	if _vision_cd <= 0.0:
		_vision_cd = 0.12
		if state == S.VENT:
			if _can_see_player():
				_scream_tick()
				_last_seen_pos = player.global_position
				_last_seen_t = _time
		elif _can_see_player() and not _ignore_sight() and _noticed():
			notice = 0.0
			if state != S.CHASE:
				_roar()
			_scream_tick()
			_set_state(S.CHASE)
			_peek_rolled = false
			_last_seen_pos = player.global_position
			_last_seen_t = _time
			if player.in_vent == null:
				_last_seen_out_t = _time
			player.last_seen_by_enemy = Time.get_ticks_msec()

	if _stare_tick(delta):
		return
	if _prey_t > 0.0:
		if state == S.CHASE:
			_prey_t = 0.0
		else:
			_prey_t -= delta
			_attack_t = maxf(_attack_t - delta, 0.0)
			velocity.x = 0.0
			velocity.z = 0.0
			move_and_slide()
			_face(delta, _prey_pos)
			_animate(delta, 0.0)
			if _prey_t <= 0.0:
				_target = _prey_pos
				_set_state(S.SEARCH)
			return
	if _door_hold > 0.0:
		_bang_door(delta)
		return
	if not _crawling and not _squeezing and state not in [S.VENT, S.STUNNED, S.DRAG]:
		_stoop(delta)
	if state in [S.PATROL, S.INVESTIGATE, S.SEARCH, S.CHASE, S.ROOM, S.TASK, S.LURK]:
		_trapped_check(delta)
	match state:
		S.PATROL:
			_retarget_cd -= delta
			if _retarget_cd <= 0.0:
				_retarget_cd = 6.0
				if diretor and diretor.entediado() and not diretor.alvo_perto(_target):
					_pick_patrol()
			if _go(_target, delta) or _stuck_t > 4.0:
				if _lurk_next:
					_start_lurk()
				else:
					_start_room()
		S.LURK:
			_lurk_tick(delta)
		S.ROOM:
			_room_tick(delta)
		S.TASK:
			_task_tick(delta)
		S.INVESTIGATE:
			_hear_cd -= delta
			if _loud_hunt and _hear_cd <= 0.0:
				_hear_scream()
			if _go(_target, delta):
				_set_state(S.SEARCH)
		S.SEARCH:
			_search_tick(delta)
		S.CHASE:
			_chase(delta)
		S.VENT:
			_vent_tick(delta)

	_muffle(delta)
	_groan_cd -= delta
	if _groan_cd <= 0.0 and state != S.LURK:  # de tocaia ele não dá um pio
		# Nick (22/12): a cada 3-4 s na caçada era demais. Gemido é pontuação, não ruído.
		_groan_cd = randf_range(14.0, 24.0) if state != S.CHASE else randf_range(8.0, 12.0)
		if not _voice.playing:
			_say_groan(randf_range(0.8, 1.05))


# --- perceber, tocaia e porta na cara ------------------------------------------------------
# Rodada 21, a partir do estudo dos jogos da Puppet Combo: o medo vem ANTES do grito.

const CHASE_K := 0.925      ## velocidade na caçada = 92,5% da sua correndo (você ~8% mais rápido)
const GIVE_UP := 5.0        ## te perdeu de vista por isto: para de seguir e vasculha
const SEEN_LIVE := 0.6      ## por este tempo depois de te ver ele segue você, não a lembrança
const NOTICE_NEAR := 5.0    ## até esta distância te ver é grito na hora
const NOTICE_TIME := 1.1    ## no limite da visão, quanto tempo te encara antes de gritar
const DOOR_HOLD := 2.0      ## porta fechada na cara dele: quanto tempo segura (Nick: 2 s)
var _notice_pos := Vector3.ZERO
var _notice_seen := -100.0
var _lurk_next := false
var _retarget_cd := 6.0
var _lurk_t := 0.0
var _door_hold := 0.0
var _door: Door
var _bangs := 0


## Está vendo você neste momento (chamado a cada checagem de visão, 0,12 s). Devolve true
## quando tem certeza. De perto ou já na caçada é na hora; de longe a certeza demora, e é a
## chance de sair da frente (ou de apagar a lanterna).
func _noticed() -> bool:
	if state == S.CHASE:
		return true
	var d := global_position.distance_to(player.global_position)
	if d <= NOTICE_NEAR:
		return true
	var need := lerpf(0.35, NOTICE_TIME, clampf((d - NOTICE_NEAR) / 15.0, 0.0, 1.0))
	if player.crouching:
		need *= 1.5
	if state in [S.INVESTIGATE, S.SEARCH, S.LURK]:
		need *= 0.6  # já está atrás de alguma coisa
	_notice_pos = player.global_position
	_notice_seen = _time
	notice = minf(notice + 0.12 / need, 1.0)
	return notice >= 1.0


## Percebeu alguma coisa: para tudo e encara, calado. Se você sumir antes do grito, ele vai
## até onde achou que viu algo. Devolve true enquanto está encarando.
func _stare_tick(delta: float) -> bool:
	if notice <= 0.0:
		return false
	if state in [S.CHASE, S.STUNNED, S.DRAG, S.VENT] or _prey_t > 0.0:
		notice = 0.0
		return false
	if _time - _notice_seen > 0.5:
		notice = 0.0
		investigate(_notice_pos)
		return false
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	_face(delta, _notice_pos)
	_animate(delta, 0.0)
	return true


func _start_lurk() -> void:
	_lurk_next = false
	state = S.LURK
	_stuck_t = 0.0
	_lurk_t = randf_range(14.0, 24.0)


## Parado, imóvel, virado para o lado de onde você viria. Só os olhos aparecem no breu.
func _lurk_tick(delta: float) -> void:
	_lurk_t -= delta
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	_face(delta * 0.3, player.global_position)
	_animate(delta, 0.0)
	if _lurk_t <= 0.0:
		_start_room()  # cansou: passa a vasculhar o cômodo normalmente


## A porta chama quando você a fechou na cara dele: ele esmurra antes de arrombar.
func hold_at_door(d: Door) -> void:
	_door = d
	_door_hold = DOOR_HOLD
	_bangs = 0


func _bang_door(delta: float) -> void:
	_door_hold -= delta
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	if not is_instance_valid(_door):
		_door_hold = 0.0
		return
	_face(delta, _door.global_position)
	_animate(delta, 0.0)
	var n := int((DOOR_HOLD - _door_hold) / (DOOR_HOLD / 3.0))
	if n > _bangs and n < 3:
		_bangs = n
		_door.shake()
	if _door_hold <= 0.0:
		_last_seen_t = maxf(_last_seen_t, _time - 4.0)  # não desiste por causa da porta
		_door.burst_open(global_position)


## Preso num cômodo sem saída andando (quarto pregado com as tábuas ainda na porta,
## onde ele chegou pelo duto): sai pelo duto, até a outra boca, e volta a patrulhar.
var _vent_transit := {}
var _trap_cd := 0.0
const PREGADO := Rect2(6.5, -26.0, 5.5, 7.0)

func _trapped_check(delta: float) -> void:
	_trap_cd -= delta
	if _trap_cd > 0.0:
		return
	_trap_cd = 1.0
	var casa := get_tree().get_first_node_in_group("casarao") as Casarao
	if casa == null or casa.pregado_door == null or casa.pregado_door.locked_by == "":
		return
	var pos := global_position
	if pos.y < Casarao.F2 - 0.5 or not PREGADO.has_point(Vector2(pos.x, pos.z)):
		return
	# Vendo o jogador ali dentro com ele, continua a caçada normal.
	if state == S.CHASE and seen_ago() < 1.0 and PREGADO.has_point(Vector2(player.global_position.x, player.global_position.z)):
		return
	for v in casa.vents:
		var inside := {}
		var other := {}
		for g in v.grates:
			var gr: Vector3 = g.room
			if absf(gr.y - pos.y) > 1.5:
				continue
			if PREGADO.has_point(Vector2(gr.x, gr.z)):
				inside = g
			else:
				other = g
		if not inside.is_empty() and not other.is_empty() and false:  # rodada 16: nunca usa duto
			_start_vent(v)
			_vent_grate = inside
			_vent_transit = other
			return


const DUCT_STARE := 2.5   ## parado na boca do duto, olhando para dentro
const DUCT_MAX := 9.0     ## no máximo isso indo até a boca
## Depois de desistir na boca, por esse tempo te ver pela grade não recomeça a caçada.
const DUCT_IGNORE := 15.0
var _duct_spot := Vector3.INF
var _duct_t := 0.0
var _duct_wait := 0.0
var _duct_gave_up := -100.0


## Ponto no cômodo em frente à boca de duto mais perto de `pos` (no mesmo andar).
func _ignore_sight() -> bool:
	if player.in_vent != null and _time - _duct_gave_up < DUCT_IGNORE:
		return true
	if _time - _unreach_t < UNREACH_IGNORE:
		var d := player.global_position - global_position
		return Vector2(d.x, d.z).length() > 2.5 or absf(d.y) > 1.5
	return false


func _duct_mouth(pos: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_d := INF
	for c in get_tree().get_nodes_in_group("casarao"):
		for v in c.vents:
			for g in v.grates:
				var room: Vector3 = g.room
				var duct: Vector3 = g.get("duct", room)
				if absf(room.y - pos.y) > 2.2:
					continue
				var d := minf(duct.distance_to(pos), room.distance_to(pos))
				if d < best_d:
					best_d = d
					best = room
	var map := agent.get_navigation_map()
	if best == Vector3.INF or best_d > 6.0:
		best = pos
	return NavigationServer3D.map_get_closest_point(map, best)


func _chase(delta: float) -> void:
	var p := player
	if p.in_vent != null and _attack_t <= 0.0:
		# Entrou no duto. Rodada 16 (pedido do Nick): ele NUNCA entra na ventilação. Vai até
		# a boca por onde você entrou, fica olhando um pouco e vasculha o cômodo.
		# (O estado VENT continua no código, mas nada mais chama _start_vent.)
		# Antes ele ia até "onde te viu por último", que era DENTRO do duto: ponto fora do
		# navmesh, e vendo você pela grade o relógio nunca vencia. Ficava andando para
		# sempre na frente da boca (Nick, 24/12).
		if _duct_spot == Vector3.INF:
			_duct_spot = _duct_mouth(p.global_position)
			_duct_t = 0.0
			_duct_wait = 0.0
		_duct_t += delta
		if _duct_wait > 0.0 or _go(_duct_spot, delta) or global_position.distance_to(_duct_spot) < 1.2:
			_duct_wait += delta
			velocity.x = 0.0
			velocity.z = 0.0
			move_and_slide()
			_face(delta, p.global_position)
			_animate(delta, 0.0)
		if _duct_wait > DUCT_STARE or _duct_t > DUCT_MAX:
			_last_seen_pos = _duct_spot  # vasculha o cômodo da boca, não o duto
			_last_seen_t = _time
			_duct_gave_up = _time
			_set_state(S.SEARCH)
		return
	_duct_spot = Vector3.INF
	if _attack_t > 0.0:
		# Recuperando do golpe: parado, mas virado para o jogador.
		_attack_t -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		var d := p.global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), delta * 6.0)
		_animate(delta, 0.0)
		if _attack_t <= 0.0:
			_last_seen_pos = p.global_position
			_last_seen_t = _time  # continua caçando de onde parou
		return
	if p.hidden_in != null:
		if p.hidden_in.seen_entering:
			# Te viu entrando: vai direto ao esconderijo e te puxa.
			if _go(p.hidden_in.global_position, delta) or global_position.distance_to(p.hidden_in.global_position) < 1.8:
				_catch()
			return
		# Não viu entrar: perde o rastro, vai até onde te viu por último e vasculha o
		# cômodo (ver _plan_search: é lá que entram os 20% de abrir um esconderijo).
		if _go(_last_seen_pos, delta) or _time - _last_seen_t > 6.0:
			_set_state(S.SEARCH)
		return

	if _lift_table != null:
		_table_hold(delta)
		return
	if p.under_table != null and p.under_table_seen:
		var front: Vector3 = p.under_table.get_meta("front")
		if _go(front, delta) or global_position.distance_to(front) < 1.0:
			_table_strike(p.under_table)
		return
	var seen_recently := _time - _last_seen_t < SEEN_LIVE
	if not seen_recently and _time - _last_seen_t < 1.2:
		# Sumiu numa quina: ainda acompanha por um instante, e assim escolhe a porta certa.
		_last_seen_pos = p.global_position
	var goal := p.global_position if seen_recently else _last_seen_pos
	var arrived := _go(goal, delta)
	if _gave_up_t == _time and global_position.distance_to(p.global_position) > CATCH_DIST:
		# Não tem como chegar até você: vasculha por aqui em vez de andar no lugar.
		_unreach_t = _time
		_last_seen_pos = global_position
		_last_seen_t = _time
		_set_state(S.SEARCH)
		return
	if seen_recently and global_position.distance_to(p.global_position) < CATCH_DIST and _reach_clear():
		_catch()
	elif not seen_recently and (arrived or _time - _last_seen_t > GIVE_UP):
		_set_state(S.SEARCH)


# --- vasculhar o cômodo ----------------------------------------------------------------
# Perdeu o jogador (escondeu, sumiu por uma porta) ou chegou num barulho: entra no cômodo
# e passa por 3 pontos dele, parando em cada um e virando para os lados. Se te viu há
# pouco, 20% de chance de UM desses pontos ser um esconderijo do cômodo: ele para na
# frente, abre, e se você estiver lá, te arranca.

var _peek_rolled := false
var _search_stops: Array = []    ## [{"pos": Vector3, "spot": HideSpot ou null}]
var _search_wait := 0.0
var _search_look := 0.0          ## direção para onde está olhando enquanto parado


var _search_room := Rect2()

func _plan_search() -> void:
	# Onde vasculhar: te viu há pouco = onde te viu por último. Veio por um barulho = onde
	# foi o ÚLTIMO barulho que ele ouviu (ex.: você correndo até o armário). Senão: onde está.
	var seen := _time - _last_seen_t < 15.0
	var heard := _time - _heard_t < 20.0
	if seen and (not heard or _last_seen_t >= _heard_t):
		_search_center = _last_seen_pos
	elif heard:
		_search_center = _target
	else:
		_search_center = global_position
	_search_stops.clear()
	_search_wait = 0.0
	_search_room = Rect2()
	var casa := get_tree().get_first_node_in_group("casarao")
	if casa:
		_search_room = casa.room_at(_search_center)
	for k in 3:
		_search_stops.append({"pos": _random_search_stop(), "spot": null})
	# Veio por barulho num cômodo com mesa de esconder: SEMPRE se abaixa e olha embaixo.
	if heard and (not seen or _heard_t > _last_seen_t):
		for t in get_tree().get_nodes_in_group("mesa_esconderijo"):
			var c: Vector3 = t.get_meta("center")
			if absf(c.y - _search_center.y) < 1.6 and _search_room.has_area() and _search_room.grow(0.3).has_point(Vector2(c.x, c.z)):
				_search_stops.insert(0, {"pos": t.get_meta("front"), "spot": null, "table": t})
	# 20%: abrir um esconderijo do cômodo (uma vez por sumiço), se te viu OU te ouviu há pouco.
	if not _peek_rolled and (seen or heard):
		_peek_rolled = true
		if randf() < peek_chance:
			var spot := _pick_peek_spot()
			if spot:
				_search_stops.insert(randi() % 3, {"pos": spot.exit_pos, "spot": spot})
				return
		# Não vai abrir nenhum, mas às vezes para na frente do SEU, encara e vai embora.
		# É só susto: não encosta em você (a regra dos 20% continua valendo).
		var mine := player.hidden_in
		if mine and _in_search_room(mine) and not mine.has_meta("porcos") and randf() < sniff_chance:
			_search_stops.insert(1, {"pos": mine.exit_pos, "spot": null, "sniff": mine})


var sniff_chance := 0.4  ## (var p/ testes)


func _in_search_room(h: HideSpot) -> bool:
	if absf(h.global_position.y - _search_center.y) > 1.6:
		return false
	var p2 := Vector2(h.global_position.x, h.global_position.z)
	if _search_room.has_area():
		return _search_room.grow(0.3).has_point(p2)
	return p2.distance_to(Vector2(_search_center.x, _search_center.z)) <= 6.0


func _random_search_stop() -> Vector3:
	var p: Vector3
	if _search_room.has_area():
		var inner := _search_room.grow(-0.7)
		p = Vector3(randf_range(inner.position.x, inner.end.x), _search_center.y, randf_range(inner.position.y, inner.end.y))
	else:
		p = _search_center + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p)


## Um esconderijo aleatório DENTRO do cômodo (mesmo andar).
func _pick_peek_spot() -> HideSpot:
	var options: Array[HideSpot] = []
	for n in get_tree().get_nodes_in_group("hide_spots"):
		var h := n as HideSpot
		if h == null or not h.is_inside_tree():
			continue
		if h.has_meta("porcos"):
			continue  # o monte de palha do chiqueiro: ele evita os porcos
		if not _in_search_room(h):
			continue
		# Ele aprende: o esconderijo que você mais usa entra mais vezes no sorteio. A chance
		# de abrir ALGUM continua 20%.
		for k in 1 + mini(h.uses, 3):
			options.append(h)
	if options.is_empty():
		return null
	return options[randi() % options.size()]


func _search_tick(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_peek_rolled = false
		_set_state(S.PATROL)
		return
	if _search_stops.is_empty():
		# Ainda não deu os 15 s: continua rodando pelo cômodo.
		_search_stops.append({"pos": _random_search_stop(), "spot": null})
	var stop: Dictionary = _search_stops[0]
	var spot = stop.spot
	var sniff = stop.get("sniff")
	var table = stop.get("table")
	if table != null:
		_table_look(stop, table, delta)
		return
	if _search_wait <= 0.0:
		if _go(stop.pos, delta) or global_position.distance_to(stop.pos) < 0.9:
			# Chegou: para e olha (num esconderijo, encara a porta dele e abre).
			_search_wait = 1.2 if spot != null else randf_range(1.2, 2.0)
			_search_look = rotation.y
			if sniff != null:
				_search_wait = 3.4
				if Sfx.has_any("farejar"):
					Sfx.play_at(Sfx.pick("farejar"), global_position + Vector3.UP * 1.6, 0.0, 10.0)
				else:
					_voice.stream = Sfx.streams["gemido"]
					_voice.pitch_scale = 0.55
					_voice.play()
			if spot != null:
				Sfx.play_at("armario", (spot as HideSpot).global_position, 0.0, 15.0)
		return
	_search_wait -= delta
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	if sniff != null:
		_face(delta * 0.6, (sniff as HideSpot).global_position)
	elif spot != null:
		var d := (spot as HideSpot).global_position - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), delta * 6.0)
	else:
		# Vira a cabeça (o corpo todo) devagar para um lado e para o outro.
		rotation.y = _search_look + sin(_search_wait * 2.2) * 0.9
	_animate(delta, 0.0)
	if _search_wait > 0.0:
		return
	_search_stops.pop_front()
	if spot != null and (spot as HideSpot).occupant == player and player.hidden_in == spot:
		_catch()


# --- mesa de jantar ---------------------------------------------------------------------------

const TABLE_LOOK := 2.2  ## tempo abaixado olhando embaixo da mesa

## Para na frente da mesa, se abaixa e olha embaixo. Achou: grita e vem levantar a mesa.
func _table_look(stop: Dictionary, table: Area3D, delta: float) -> void:
	var c: Vector3 = table.get_meta("center")
	if not stop.get("arrived", false):
		if _go(stop.pos, delta) or global_position.distance_to(stop.pos) < 0.9:
			stop["arrived"] = true
			_search_wait = TABLE_LOOK
		return
	_search_wait -= delta
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	_face(delta * 0.6, c)
	_animate(delta, 0.0)
	# Dobra na cintura e afunda um pouco (joelhos) até olhar por baixo do tampo, e volta.
	var k := clampf(minf(TABLE_LOOK - _search_wait, _search_wait) / 0.5, 0.0, 1.0)
	torso.rotation.x = lerpf(-0.38, -1.35, k)
	head_n.rotation.x = 0.6 * k  # cabeça virada para baixo da mesa
	model.position.y = -0.45 * k
	if _search_wait > TABLE_LOOK * 0.45 and _search_wait - delta <= TABLE_LOOK * 0.45:
		if player.under_table == table and player.hidden_in == null:
			player.under_table_seen = true
			model.position.y = 0.0
			_search_stops.clear()
			_last_seen_pos = player.global_position
			_last_seen_t = _time
			_roar()
			_set_state(S.CHASE)
			return
	if _search_wait <= 0.0:
		model.position.y = 0.0
		_search_stops.pop_front()


## Te viu embaixo da mesa (rodada 24, Nick): levanta o tampo bem alto e fica te encarando
## por TABLE_HOLD segundos. É a sua chance de sair correndo: só golpeia se você continuar
## lá embaixo quando o tempo acabar. Depois baixa a mesa e segue a caçada.
const TABLE_HOLD := 1.8
var _lift_table: Area3D = null
var _lift_t := 0.0
var _lift_base := Vector3.ZERO


func _table_strike(table: Area3D) -> void:
	var lid: Node3D = table.get_meta("lid")
	if lid == null or lid.has_meta("lifting"):
		return
	lid.set_meta("lifting", true)
	_lift_table = table
	_lift_t = TABLE_HOLD
	_lift_base = lid.position
	_face(1.0, player.global_position)
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lid, "position:y", _lift_base.y + 0.75, 0.3)
	tw.parallel().tween_property(lid, "rotation:x", -0.5, 0.3)
	Sfx.play_at(Sfx.pick("arrastar") if Sfx.has_any("arrastar") else "porta_bate", lid.global_position, 2.0, 20.0)
	_roar()


## Baixa a mesa levantada (fim da encarada, ou foi interrompido: tiro, captura...).
func _drop_table() -> void:
	if _lift_table == null:
		return
	var lid: Node3D = _lift_table.get_meta("lid")
	_lift_table = null
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(lid, "position:y", _lift_base.y, 0.3)
	tw.parallel().tween_property(lid, "rotation:x", 0.0, 0.3)
	tw.tween_callback(func(): lid.remove_meta("lifting"))


func _table_hold(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	_face(delta * 4.0, player.global_position)
	_animate(delta, 0.0)
	_lift_t -= delta
	if _lift_t > 0.0:
		return
	var table := _lift_table
	_drop_table()
	_last_seen_pos = player.global_position
	_last_seen_t = _time
	if player.under_table == table:
		_catch()  # ficou parado lá embaixo


# --- grito "ele te viu" ---------------------------------------------------------------------
# Enquanto ele te vê, um grito atrás do outro (3 variações, nunca a mesma em seguida).

var _scream: AudioStreamPlayer
var _scream_last := -1


func _scream_tick() -> void:
	if _scream != null and is_instance_valid(_scream) and _scream.playing:
		return
	var k := randi() % Sfx.SCREAMS
	if k == _scream_last:
		k = (k + 1) % Sfx.SCREAMS
	_scream_last = k
	# ALTO de propósito (pedido do Nick, 2x): o limitador do Master segura o pico, então
	# o volume extra vira "pressão" em vez de estalo digital.
	# O som em si já sai no teto (grito "denso", ver Sfx._scream) e o main abaixa o resto
	# enquanto ele grita. +8 dB a mais só passa pelo limitador do Master.
	_scream = Sfx.play("visto_%d" % k, 4.0, 0.0)


## O golpe só acerta se não tiver parede no meio (antes ele batia através da parede)
## e se o jogador estiver no mesmo nível (nada de bater do andar de baixo).
func _reach_clear() -> bool:
	var p := player
	if absf(p.global_position.y - global_position.y) > 1.2:
		return false
	var from := global_position + Vector3.UP * (0.45 if _crawling else 1.3)
	var to := p.global_position + Vector3.UP * (0.45 if p.crouching else 1.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | Door.LAYER)
	q.exclude = [get_rid(), p.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# --- dutos de ventilação ------------------------------------------------------------------
# Um duto é um Dictionary do Casarao: "a"/"b" (pontas da linha do centro, no piso do duto),
# "grates": [{"room": ponto no cômodo, "duct": ponto dentro do duto}].

const CRAWL_SPEED := 1.0  ## agachado o jogador anda 1,4: no duto ele é mais lento que você
const VENT_ENTER_TIME := 1.5  ## tempo se espremendo para entrar pela boca do duto
const VENT_EXIT_TIME := 1.4   ## e para sair
const VENT_GRACE := 0.8       ## logo depois de entrar ainda não consegue bater
var _vent = null          ## duto em que ele está (ou vai entrar)
var _vent_grate: Dictionary
var _vent_inside := false
var _vent_wait := 0.0      ## contagem de entrar/sair
var _vent_grace := 0.0
var _vent_exit: Dictionary = {}
var _crawling := false
var _col: CollisionShape3D


func _start_vent(v: Dictionary) -> void:
	_vent = v
	_vent_inside = false
	# Entra pela grade mais perto DELE (normalmente a mesma por onde o jogador entrou).
	var best: Dictionary = v.grates[0]
	for g in v.grates:
		if global_position.distance_to(g.room) < global_position.distance_to(best.room):
			best = g
	_vent_grate = best
	_vent_wait = 0.0
	_vent_exit = {}
	_set_state(S.VENT)


func _vent_tick(delta: float) -> void:
	var p := player
	if not _vent_inside:
		if _vent_wait <= 0.0:
			# Vai até a grade pelo navmesh...
			if _go(_vent_grate.room, delta) or global_position.distance_to(_vent_grate.room) < 1.0:
				# ...e se espreme para dentro (animação em _squeeze_in). Esse tempo é a
				# vantagem do jogador.
				_vent_wait = VENT_ENTER_TIME
				_squeeze_from = global_position
				_squeezing = true
				_col.disabled = true  # atravessa a boca do duto sem enroscar na parede
				_roar()
			return
		_vent_wait -= delta
		_squeeze_in(delta)
		if _vent_wait <= 0.0:
			_squeezing = false
			_col.disabled = false
			_set_crawl(true)
			global_position = _vent_grate.duct
			_vent_inside = true
			_vent_grace = VENT_GRACE
		return
	_vent_grace -= delta
	if not _vent_exit.is_empty():
		# Saindo pela boca: a cabeça e os braços aparecem primeiro, se arrasta para fora
		# e levanta (animação em _squeeze_out).
		_vent_wait -= delta
		_squeeze_out(delta)
		if _vent_wait <= 0.0:
			_squeezing = false
			_col.disabled = false
			global_position = _vent_exit.room
			_set_crawl(false)
			_vent = null
			_vent_exit = {}
			if not _vent_transit.is_empty():
				_vent_transit = {}
				_set_state(S.PATROL)  # só estava saindo do quarto: não sabe onde você está
				return
			_last_seen_pos = p.global_position
			_last_seen_t = _time
			_set_state(S.CHASE)
		return
	var target: Vector3
	var leaving: bool = p.in_vent != _vent
	if not leaving:
		target = _on_line(_vent, p.global_position)
		if global_position.distance_to(p.global_position) < CATCH_DIST and _attack_t <= 0.0 \
				and _vent_grace <= 0.0 and _reach_clear():
			_catch()
			return
	else:
		# O jogador saiu: rasteja até a grade mais perto dele e sai atrás.
		var g: Dictionary = _vent.grates[0]
		for gg in _vent.grates:
			if p.global_position.distance_to(gg.room) < p.global_position.distance_to(g.room):
				g = gg
		if not _vent_transit.is_empty():
			g = _vent_transit  # saindo de um cômodo sem saída: vai para a outra boca
		target = g.duct
		if Vector2(target.x - global_position.x, target.z - global_position.z).length() < 0.4:
			_vent_exit = g
			_vent_wait = VENT_EXIT_TIME
			_squeeze_from = global_position
			_squeezing = true
			_col.disabled = true
			return
	if _attack_t > 0.0:
		_attack_t -= delta
		velocity = Vector3.ZERO
		move_and_slide()
		_animate(delta, 0.0)
		return
	var dir := target - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		dir = dir.normalized()
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), delta * 10.0)
	else:
		dir = Vector3.ZERO
	velocity.x = dir.x * CRAWL_SPEED
	velocity.z = dir.z * CRAWL_SPEED
	move_and_slide()
	_animate(delta, CRAWL_SPEED * dir.length())


# --- animação de entrar/sair do duto ---------------------------------------------------------
# Entrando: em ~0,45 s se joga de quatro na frente da boca (o corpo deita para frente),
# depois se puxa para dentro em 5 trancos com os braços, a chapa batendo a cada puxão.
# Saindo: o contrário (braços e cabeça primeiro, arrasta o corpo, levanta).

var _squeezing := false
var _squeeze_from := Vector3.ZERO
var _squeeze_pulls := 0
const DROP_TIME := 0.4
const PULLS := 5


## 0 = em pé, 1 = deitado rastejando.
func _squeeze_pose(k: float) -> void:
	model.rotation.x = lerpf(0.0, -1.3, k)
	model.position.y = lerpf(0.0, 0.35, k)
	model.scale = Vector3.ONE * lerpf(MODEL_SCALE, 1.0, k)


## Progresso em trancos: `PULLS` puxões, cada um rápido no começo e parando no fim.
func _pulls(k: float) -> float:
	var x := clampf(k, 0.0, 1.0) * PULLS
	var i := floorf(x)
	if i >= PULLS:
		return 1.0
	var f := x - i
	return (i + 1.0 - pow(1.0 - f, 3.0)) / PULLS


func _pull_sound(k: float, at: Vector3) -> void:
	var n := int(clampf(k, 0.0, 1.0) * PULLS)
	if n != _squeeze_pulls:
		_squeeze_pulls = n
		Sfx.play_at("metal", at + Vector3.UP * 0.4, -3.0 + randf() * 3.0, 22.0)


func _face(delta: float, to: Vector3) -> void:
	var d := to - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), delta * 10.0)


func _squeeze_in(delta: float) -> void:
	velocity = Vector3.ZERO
	var e := VENT_ENTER_TIME - _vent_wait
	_face(delta, _vent_grate.duct)
	# Deitado, a cabeça fica ~1,9 m à frente da origem dele: para a cabeça cair bem na
	# boca do duto (e o corpo todo ainda aparecer no cômodo), ele se joga de um ponto 1 m
	# para trás da frente da boca e depois se puxa até a linha do duto.
	var dir: Vector3 = _vent_grate.duct - _vent_grate.room
	dir.y = 0.0
	dir = dir.normalized()
	var start: Vector3 = _vent_grate.room - dir * 1.0
	if e < DROP_TIME:
		_squeeze_pose(e / DROP_TIME)
		global_position = _squeeze_from.lerp(start, e / DROP_TIME)
		_squeeze_pulls = 0
	else:
		var k := (e - DROP_TIME) / (VENT_ENTER_TIME - DROP_TIME)
		_squeeze_pose(1.0)
		global_position = start.lerp(_vent_grate.duct, _pulls(k))
		_pull_sound(k, global_position)
	_animate(delta, 0.0)


func _squeeze_out(delta: float) -> void:
	velocity = Vector3.ZERO
	var e := VENT_EXIT_TIME - _vent_wait
	var slide := VENT_EXIT_TIME - DROP_TIME
	_face(delta, _vent_exit.room)
	if e < slide:
		var k := e / slide
		_squeeze_pose(1.0)
		global_position = _squeeze_from.lerp(_vent_exit.room, _pulls(k))
		_pull_sound(k, global_position)
	else:
		_squeeze_pose(1.0 - (e - slide) / DROP_TIME)
		global_position = _vent_exit.room
	_animate(delta, 0.0)


## Parado, virado para `look_at_pos` (entrando/saindo do duto).
func _hold_still(delta: float, look_at_pos: Vector3) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	var d := look_at_pos - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), delta * 6.0)
	_animate(delta, 0.0)


## Ponto da linha do duto mais perto de `pos` (na altura do piso do duto).
func _on_line(v: Dictionary, pos: Vector3) -> Vector3:
	var a: Vector3 = v.a
	var b: Vector3 = v.b
	var ab := b - a
	var t := clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t


## Rastejando: colisão baixa (cabe no duto) e o corpo deitado para frente.
func _set_crawl(on: bool) -> void:
	_crawling = on
	var cap := _col.shape as CapsuleShape3D
	cap.height = 0.9 if on else STAND_H
	_col.position.y = cap.height / 2.0
	model.rotation.x = -1.3 if on else 0.0
	model.position.y = 0.35 if on else 0.0
	model.scale = Vector3.ONE * (1.0 if on else MODEL_SCALE)  # deitado não cabe com 2,4 m


## Teto baixo em cima (jaula, vão de porta): o modelo encolhe/curva para a cabeça não
## atravessar as barras; volta ao tamanho normal quando sai.
var _stoop_cd := 0.0
var _stoop_scale := MODEL_SCALE

func _stoop(delta: float) -> void:
	_stoop_cd -= delta
	if _stoop_cd <= 0.0:
		_stoop_cd = 0.1
		var from := global_position + Vector3.UP * 1.0
		var q := PhysicsRayQueryParameters3D.create(from, global_position + Vector3.UP * 2.6, 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		_stoop_scale = MODEL_SCALE
		if hit:
			var h: float = hit.position.y - global_position.y
			_stoop_scale = clampf((h - 0.08) / 2.0, 0.85, MODEL_SCALE)
	var sc := lerpf(model.scale.y, _stoop_scale, clampf(delta * 6.0, 0.0, 1.0))
	model.scale = Vector3.ONE * sc


## Segundos desde a última vez que ele viu o jogador (música/coração usam isso).
func seen_ago() -> float:
	return _time - _last_seen_t


## O cachorro solto chegou perto: golpe nele. Devolve false se ele está ocupado com o
## jogador (caçando, atordoado, arrastando) e passa reto.
func strike_dog(at: Vector3) -> bool:
	if frozen or state in [S.CHASE, S.STUNNED, S.DRAG, S.IDLE, S.VENT] or _prey_t > 0.0:
		return false
	_prey_pos = at
	_prey_t = ATTACK_TIME + PREY_STARE
	_attack_t = ATTACK_TIME
	_loud_hunt = false
	get_tree().create_timer(0.2).timeout.connect(func():
		Sfx.play_at("golpe", at + Vector3.UP * 0.5, 4.0, 30.0))
	return true


var drag_speed := 0.0  ## > 0: arrastando o jogador (cena da captura)

func _catch() -> void:
	if Game.hp > 1:
		# 1º golpe: machuca, mas não derruba.
		Game.hp -= 1
		_attack_t = ATTACK_TIME
		Sfx.play_at("golpe", global_position + Vector3.UP, 4.0, 30.0)
		Game.player_hit.emit(global_position)
		return
	_set_state(S.DRAG)
	Game.player_caught.emit()


## Anda em direção a `goal` pelo navmesh. Devolve true quando chegou.
var _unstick_t := 0.0
var _unstick_sign := 1.0

var _link_exit := Vector3.INF
var _link_t := 0.0
var _repath_t := 0.0  ## quanto falta para pedir o caminho de novo
var _sweep: PhysicsShapeQueryParameters3D
var _wp := 1            ## ponto do caminho que ele está seguindo

## Enroscado no batente (rodada 21): com path_desired 0,6 ele às vezes dá por vencido o ponto DO
## OUTRO LADO da porta antes de passar por ela, mira na diagonal e fica se esfregando na quina.
## Como escorrega um pouco a cada quadro, o _stuck_t nunca enchia, e ele passava minutos preso
## (na simulação, até 10 min na porta da biblioteca). Aqui conta o deslocamento de verdade: menos de 35 cm
## em 1 s andando → refaz o caminho seguindo cada ponto de perto por um instante.
var _jam_at := Vector3.ZERO
var _jam_t := 0.0
var _jam_fix := 0.0

func _jam_check(goal: Vector3, delta: float) -> void:
	if _jam_fix > 0.0:
		_jam_fix -= delta
		if _jam_fix <= 0.0:
			agent.path_desired_distance = 0.6
	_jam_t += delta
	if _jam_t < 1.0:
		return
	# Depois de uma pausa (_go não foi chamado) a amostra é velha: só mede se veio andando.
	if _jam_t < 1.0 + delta * 1.5 and _time - _jam_since < 1.2 and global_position.distance_to(_jam_at) < 0.35 \
			and global_position.distance_to(goal) > 1.2:
		# 0,4 e não menos: o navmesh fica 0,3-0,35 m acima dos pés dele. Com 0,2 o agente
		# nunca dava o 1º ponto por alcançado (estava "no pé" mas 0,35 m abaixo) e ele ia
		# e voltava no mesmo lugar para sempre (Nick, 24/12: "fica andando infinito").
		agent.path_desired_distance = 0.4
		agent.target_position = global_position  # troca o alvo para obrigar a refazer o caminho
		_jam_fix = 1.6
	_jam_t = 0.0
	_jam_since = _time
	_jam_at = global_position


var _jam_since := -100.0

# Vigia de progresso (Nick, 24/12: "fica andando infinito"). O teste de "preso" só pega
# quando ele PARA; indo e voltando no mesmo lugar ele nunca parava. Aqui mede o quanto falta
# do caminho: se em 4 s não diminuiu meio metro (com o alvo parado), refaz o caminho e
# desvia; se mais 4 s e nada, desiste desse alvo (quem chamou escolhe outra coisa).
const PROG_WINDOW := 9  ## amostras de 0,5 s = 4 s
var _prog_samples: Array[float] = []
var _prog_goal := Vector3.INF
var _prog_sample := 0.0
var _prog_tries := 0


func _path_left() -> float:
	var path := agent.get_current_navigation_path()
	if path.size() < 2:
		return Vector2(agent.target_position.x - global_position.x, agent.target_position.z - global_position.z).length()
	var k := clampi(_wp, 0, path.size() - 1)
	var total := Vector2(path[k].x - global_position.x, path[k].z - global_position.z).length()
	for i in range(k, path.size() - 1):
		total += path[i].distance_to(path[i + 1])
	return total


func _progress_check(goal: Vector3, delta: float) -> bool:
	if goal.distance_to(_prog_goal) > 0.75:
		_prog_goal = goal
		_prog_samples.clear()
		_prog_tries = 0
		_prog_sample = 0.6  # o caminho novo ainda não chegou
	_prog_sample -= delta
	if _prog_sample > 0.0:
		return false
	_prog_sample = 0.5
	var left := _path_left()
	_prog_samples.append(left)
	if _prog_samples.size() > PROG_WINDOW:
		_prog_samples.pop_front()
	# Janela de 4 s: compara com o que faltava 4 s atrás (não com o melhor de todos, que
	# podia vir de um caminho velho e nunca mais ser batido).
	if left < 1.0 or _prog_samples.size() < PROG_WINDOW or _prog_samples[0] - left > 0.5:
		if _prog_samples.size() >= PROG_WINDOW and _prog_samples[0] - left > 0.5:
			_prog_tries = 0
		return false
	_prog_samples.clear()
	_prog_tries += 1
	if _prog_tries >= 2:
		_prog_tries = 0
		print_verbose("Corpo-Seco: sem progresso até %s, desistiu" % goal)
		stuck_giveups += 1
		_gave_up_t = _time
		return true
	agent.target_position = global_position  # obriga a refazer o caminho
	_repath_t = 0.0
	_unstick_t = 0.8
	_unstick_sign = -_unstick_sign
	return false

## Quantas vezes desistiu de um alvo por falta de progresso (testes).
var stuck_giveups := 0
var _gave_up_t := -100.0
## Desistiu de te alcançar (lugar onde ele não chega: buraco, escada de corda, em cima de
## algo). Por um tempo te ver de longe não recomeça a caçada.
var _unreach_t := -100.0
const UNREACH_IGNORE := 10.0

func _go(goal: Vector3, delta: float) -> bool:
	if _link_exit != Vector3.INF:
		_link_t -= delta
		var to_exit := _link_exit - global_position
		to_exit.y = 0.0
		if to_exit.length() < 0.35 or _link_t <= 0.0:
			_link_exit = Vector3.INF
			_repath_t = 0.0
		else:
			var dl := to_exit.normalized()
			velocity.x = dl.x * _speed()
			velocity.z = dl.z * _speed()
			move_and_slide()
			rotation.y = lerp_angle(rotation.y, atan2(-dl.x, -dl.z), delta * 8.0)
			_animate(delta, _speed())
			return false
	_jam_check(goal, delta)
	# Pedir o caminho recalcula tudo, mesmo com o alvo igual. A cada quadro era caro e o
	# caminho novo sempre começava nos pés dele, então a quina mais próxima era pulada.
	_repath_t -= delta
	if _repath_t <= 0.0 or goal.distance_to(agent.target_position) > 0.25:
		_repath_t = 0.5
		agent.target_position = goal
	var flat_dist := Vector2(goal.x - global_position.x, goal.z - global_position.z).length()
	# Casa de 2 andares: o alvo bem em cima/embaixo dele NÃO conta como chegou.
	if flat_dist < 0.9 and absf(goal.y - global_position.y) < 1.6:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_animate(delta, 0.0)
		return true
	var next := _next_point()
	# Alvo fora do navmesh (em cima de móvel, canto apertado): parar no ponto mais perto já
	# é chegar. Antes ele ficava indo e voltando em volta desse ponto.
	var last := agent.get_final_position()
	if Vector2(last.x - global_position.x, last.z - global_position.z).length() < 0.2 \
			and absf(last.y - global_position.y) < 1.0 and absf(goal.y - global_position.y) < 1.6 and flat_dist < 2.0:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_animate(delta, 0.0)
		return true
	if _progress_check(goal, delta):
		return true
	var dir := next - global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		# O ponto do caminho está no pé dele: segue para o próximo ponto que não esteja.
		# Ir reto até o alvo aqui era o vai-e-volta infinito (o alvo fica do outro lado da
		# parede, ele andava 0,5 m para lá, refazia o caminho e voltava).
		var path := agent.get_current_navigation_path()
		for k in range(_wp, path.size()):
			var d := path[k] - global_position
			d.y = 0.0
			if d.length() > 0.12:
				dir = d
				break
	if dir.length() < 0.05:
		# Sem caminho (navmesh ainda não pronto, ou alvo fora dele): vai reto.
		dir = goal - global_position
		dir.y = 0.0
	dir = dir.normalized()
	# Preso numa quina (ex.: topo da escada): por meio segundo desvia ~70° para um lado.
	if _unstick_t > 0.0:
		_unstick_t -= delta
		dir = dir.rotated(Vector3.UP, _unstick_sign * 1.2)
	var spd := _speed()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	var before := global_position
	move_and_slide()
	# Detecta se ficou preso em algum canto: desiste do alvo.
	if before.distance_to(global_position) < spd * delta * 0.2:
		_stuck_t += delta
		if _unstick_t <= 0.0 and fmod(_stuck_t, 0.9) > 0.35:
			_unstick_t = 0.5
			_unstick_sign = -_unstick_sign
		if _stuck_t > 2.5:
			_stuck_t = 0.0
			return true
	else:
		_stuck_t = 0.0
	# Gira suavemente para a direção do movimento.
	var yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, yaw, delta * 8.0)
	_animate(delta, spd)
	return false


## Próximo ponto do caminho. O agente dá um ponto por alcançado a 0,6 m, e numa quina isso
## mandava ele cortar por dentro da parede (ficava indo e voltando no topo da escada do
## porão). Aqui ele só pula o ponto se a passagem até o seguinte está livre; senão vai até ele.
func _next_point() -> Vector3:
	var fallback := agent.get_next_path_position()  # também atualiza o caminho e os links
	var path := agent.get_current_navigation_path()
	if path.size() < 2:
		return fallback
	# Nunca passa na frente do agente: é ele quem avisa que chegou num link (porta da frente).
	while _wp < mini(agent.get_current_navigation_path_index(), path.size() - 1):
		var d := Vector2(path[_wp].x - global_position.x, path[_wp].z - global_position.z).length()
		if d > 0.6 or (d > 0.12 and not _clear_to(path[_wp + 1])):
			break
		_wp += 1
	return path[mini(_wp, path.size() - 1)]


## Varre uma esfera na altura do peito, só no começo do trecho (a escada sobe pouco nessa
## distância). Raios não servem: a parede fina passa entre eles.
func _clear_to(point: Vector3) -> bool:
	var dir := point - global_position
	dir.y = 0.0
	if _sweep == null:
		var ball := SphereShape3D.new()
		ball.radius = 0.2
		_sweep = PhysicsShapeQueryParameters3D.new()
		_sweep.shape = ball
		_sweep.collision_mask = 1
		_sweep.exclude = [get_rid()]
	_sweep.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP)
	_sweep.motion = dir.limit_length(0.9)
	return get_world_3d().direct_space_state.cast_motion(_sweep)[0] >= 1.0


## Só para prints de conferência (não te vê).
var dev_blind := false


func _can_see_player() -> bool:
	var p := player
	if p.hidden_in != null or dev_blind:
		return false
	var eye := global_position + Vector3(0, 0.5 if _crawling else EYE_H, 0)
	var target := p.eye_position()
	var to_p := target - eye
	var dist := to_p.length()
	# Alcance depende do que o jogador está fazendo.
	# A lanterna NÃO conta (Nick, 22/12): na casa escura ela é obrigatória, e com ela ele
	# te via a 30 m e não largava mais. Só agachar encurta.
	var range_m := 16.0
	if p.crouching:
		range_m = 8.0
	if state == S.CHASE:
		range_m += 8.0
	if dist > range_m:
		return false
	# Embaixo da mesa: some da vista, a não ser que ele tenha te visto entrar.
	if p.under_table != null:
		return p.under_table_seen and dist < 12.0
	# Só esbarrando nele (< 0,8 m) ele te sente de costas. Antes eram 2 m: passava do
	# seu lado sem virar e te atacava (Nick, 22/12).
	if dist > 0.8:
		var fwd := -global_basis.z
		if fwd.dot(to_p.normalized()) < FOV_DOT:
			return false
	# Linha de visão bloqueada por paredes (1) e milharal/mato (camada 3 = bit 4).
	var q := PhysicsRayQueryParameters3D.create(eye, target, 1 | 4 | Door.LAYER)  # porta fechada tampa a visão
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _pick_patrol() -> void:
	if patrol_points.is_empty():
		_target = global_position
		return
	_lurk_next = false
	if diretor:
		var n := diretor.proxima_parada(patrol_points, global_position)
		_target = n.pos
		_lurk_next = n.tocaia
		return
	# Sem diretor: sorteio simples, nunca o cômodo de onde acabou de sair.
	for _try in 6:
		_target = patrol_points[randi() % patrol_points.size()]
		if _target.distance_to(global_position) > 4.0:
			break


# --- rotina: vasculhar cômodos e fazer tarefas ------------------------------------------------
# Pedido do Nick (rodada 12): nada de "entra no quarto, fica 2 s e sai". Ele entra em cada
# cômodo da patrulha e VASCULHA por ~15 s (anda até 2-3 pontos, para, olha em volta). A cada
# 4 a 6 cômodos faz uma TAREFA de 2 a 3 minutos num lugar que faz sentido. Qualquer barulho
# ou te ver interrompe (vira INVESTIGATE / CHASE como sempre).

const ROOM_TIME := 15.0
const TASK_MIN := 120.0
const TASK_MAX := 180.0
## Tarefas: onde ele fica, para onde olha.
const TASKS := {
	"comer": {"at": Vector3(5.0, CasaraoAla.BF, -17.7), "face": Vector3(5.0, CasaraoAla.BF, -16.6)},
	"oratorio": {"at": Vector3(19.5, 0.0, -17.5), "face": Vector3(19.5, 0.0, -16.3)},
	"caldeira": {"at": Vector3(20.0, CasaraoAla.BF, -25.0), "face": Vector3(20.0, CasaraoAla.BF, -27.0)},
	"ronda": {},
}

var _room_t := 0.0
var _room_rect := Rect2()
var _room_stop := Vector3.INF
var _room_wait := 0.0
var _room_look := 0.0
var _rooms_done := 0
var _task_after := 5
var _task := ""
var _last_task := ""
var _task_t := 0.0
var _task_arrived := false
var _task_snd := 0.0
var _round: Array = []     ## ronda: [{"pos", "door"}] (porta aberta para fechar, ou um ponto para olhar)


func _start_room() -> void:
	state = S.ROOM
	_stuck_t = 0.0
	_room_t = ROOM_TIME
	_room_wait = 0.0
	_room_stop = Vector3.INF
	_room_rect = Rect2()
	var casa := get_tree().get_first_node_in_group("casarao")
	if casa:
		_room_rect = casa.room_at(global_position)


func _room_tick(delta: float) -> void:
	_room_t -= delta
	# Longe do jogador há tempo demais: olha o cômodo por cima e segue (o Diretor chama).
	var bored := diretor != null and diretor.entediado()
	if bored and not diretor.alvo_perto(global_position):
		_room_t = minf(_room_t, 3.0)
	if _room_t <= 0.0:
		_rooms_done += 1
		# A tarefa de 2-3 min só começa se ele passou perto há pouco: emendada numa calmaria,
		# dava mais de 10 minutos sem nenhum sinal dele.
		if _rooms_done >= _task_after and not bored:
			_start_task()
		else:
			_set_state(S.PATROL)
		return
	if _room_wait > 0.0:
		# Parado, virando devagar para um lado e para o outro.
		_room_wait -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		rotation.y = _room_look + sin(_room_wait * 1.6) * 1.1
		_animate(delta, 0.0)
		if _room_wait <= 0.0:
			_room_stop = Vector3.INF
		return
	if _room_stop == Vector3.INF:
		var p: Vector3
		if _room_rect.has_area():
			var inner := _room_rect.grow(-0.6)
			p = Vector3(randf_range(inner.position.x, inner.end.x), global_position.y, randf_range(inner.position.y, inner.end.y))
		else:
			p = global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
		_room_stop = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p)
		_stuck_t = 0.0
	if _go(_room_stop, delta) or global_position.distance_to(_room_stop) < 0.8 or _stuck_t > 3.0:
		_room_wait = randf_range(3.0, 4.0)
		_room_look = rotation.y


func _start_task() -> void:
	_rooms_done = 0
	_task_after = randi_range(4, 6)
	var options: Array = TASKS.keys().filter(func(k): return k != _last_task)
	_task = options[randi() % options.size()]
	_last_task = _task
	_task_t = randf_range(TASK_MIN, TASK_MAX)
	_task_arrived = false
	_task_snd = 1.0
	_round.clear()
	if _task == "ronda":
		_plan_round()
	state = S.TASK
	_stuck_t = 0.0


## Ronda: fecha as portas que o jogador deixou abertas e vai olhar o que mudou
## (corrente cortada, grade do sótão arrancada, tábuas do quarto pregado no chão).
func _plan_round() -> void:
	var casa := get_tree().get_first_node_in_group("casarao") as Casarao
	if casa == null:
		return
	for d in casa.doors:
		if d.is_open and d.locked_by == "":
			_round.append({"pos": d.global_position, "door": d})
	var ex := casa.extras
	if ex:
		if ex.chain_door and ex.chain_door.locked_by == "":
			_round.append({"pos": ex.chain_door.global_position + Vector3(-1.0, 0, 0), "door": null})
		if ex.attic_open:
			var hc := CasaraoExtras.ATTIC_HATCH.get_center()
			_round.append({"pos": Vector3(hc.x, Casarao.F2, hc.y - 1.0), "door": null})
	if casa.pregado_door and casa.pregado_door.locked_by == "":
		_round.append({"pos": casa.pregado_door.global_position + Vector3(0, 0, -1.0), "door": null})
	_round.shuffle()
	if _round.size() > 8:
		_round.resize(8)


func _task_tick(delta: float) -> void:
	_task_t -= delta
	if _task_t <= 0.0:
		_task = ""
		_set_state(S.PATROL)
		return
	if _task == "ronda":
		_round_tick(delta)
		return
	var spot: Dictionary = TASKS[_task]
	if not _task_arrived:
		if _go(spot.at, delta) or global_position.distance_to(spot.at) < 0.7 or _stuck_t > 6.0:
			_task_arrived = true
		return
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	var d: Vector3 = spot.face - global_position
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), delta * 4.0)
	_animate(delta, 0.0)
	# Mexe os braços na tarefa (comendo, quebrando, atiçando o fogo).
	var k := sin(_time * (5.0 if _task == "comer" else 2.5))
	arm_r.rotation.x = -1.1 + k * 0.35
	arm_l.rotation.x = -0.9 - k * 0.25
	_task_snd -= delta
	if _task_snd > 0.0:
		return
	var at := global_position + Vector3.UP * 1.2
	match _task:
		"comer":
			_task_snd = randf_range(1.4, 2.2)
			Sfx.play_at("mastigar", at, 2.0, 16.0)
		"oratorio":
			_task_snd = randf_range(4.0, 7.0)
			Sfx.play_at("vidro" if randf() < 0.4 else "tabua", at, -4.0, 20.0)
		"caldeira":
			_task_snd = randf_range(1.8, 3.0)
			Sfx.play_at("metal", at, -2.0, 20.0)


func _round_tick(delta: float) -> void:
	if _round.is_empty():
		_task_t = 0.0
		return
	var r: Dictionary = _round[0]
	var door = r.door
	var pos: Vector3 = r.pos
	if door != null and not (door as Door).is_open:
		_round.pop_front()  # alguém (ou ele) já fechou
		return
	if _room_wait > 0.0:
		_room_wait -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		rotation.y = _room_look + sin(_room_wait * 1.6) * 0.8
		_animate(delta, 0.0)
		if _room_wait <= 0.0:
			_round.pop_front()
		return
	var arrived := _go(pos, delta) or global_position.distance_to(pos) < (1.4 if door != null else 0.8)
	if arrived or _stuck_t > 5.0:
		if door != null:
			(door as Door).toggle(global_position, true)  # fecha com força (bate)
			_room_wait = 1.0
		else:
			_room_wait = 3.5  # olha o estrago
		_room_look = rotation.y


func _random_near(center: Vector3, r: float) -> Vector3:
	var p := center + Vector3(randf_range(-r, r), 0, randf_range(-r, r))
	var map := get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, p)


func _roar() -> void:
	_say_groan(0.7, 6.0)


## Gemido dele. O volume é sempre redefinido: o rugido (+6 dB) ficava valendo para todos os
## gemidos seguintes.
func _say_groan(pitch: float, volume_db := 0.0) -> void:
	# Tiro e rugido também gemem: o periódico espera um pouco depois deles.
	_groan_cd = maxf(_groan_cd, 6.0)
	_voice.stream = Sfx.streams["gemido"]
	_voice.pitch_scale = pitch
	_voice.volume_db = volume_db
	_voice.play()


## Abafa a voz e os passos dele quando há parede, porta fechada ou piso entre ele e o jogador.
func _muffle(delta: float) -> void:
	_muffle_t -= delta
	if _muffle_t > 0.0:
		return
	_muffle_t = 0.15
	var bus := Sfx.bus_at(global_position + Vector3.UP * 1.2)
	_voice.bus = bus
	_steps.bus = bus


# --- animação procedural ---------------------------------------------------------

func _animate(delta: float, spd: float) -> void:
	# A fase do passo é acumulada (e não _time * velocidade): mudar de velocidade não faz
	# mais as pernas "pularem" de posição.
	var amp := clampf(spd / 4.0, 0.0, 1.0) * 0.7
	_gait += delta * spd * 2.2
	_amp = lerpf(_amp, amp, clampf(delta * 8.0, 0.0, 1.0))
	amp = _amp
	var s := sin(_gait)
	var c := cos(_gait)
	# Manca: a perna direita dá um passo mais curto e arrasta o pé.
	leg_l.rotation.x = s * amp + 0.06
	leg_r.rotation.x = -s * amp * 0.78 + 0.02
	# O joelho dobra quando a perna está vindo para a frente (tirando o pé do chão).
	knee_l.rotation.x = -maxf(c, 0.0) * amp * 1.45 - 0.10
	knee_r.rotation.x = -maxf(-c, 0.0) * amp * 0.95 - 0.10
	# Peso: o quadril cai a cada passo, joga para o lado da perna de apoio e torce; o tronco
	# torce ao contrário. Parado, só a respiração curta e um balanço lento.
	var breath := sin(_time * 1.7)
	hips.position.y = 1.0 - absf(s) * amp * 0.10 - 0.012 + breath * 0.004
	hips.position.x = -c * amp * 0.05 + sin(_time * 0.6) * 0.012 * (1.0 - minf(amp * 3.0, 1.0))
	hips.rotation.z = c * amp * 0.10
	hips.rotation.y = s * amp * 0.22
	torso.rotation.y = -s * amp * 0.40
	torso.rotation.z = -c * amp * 0.12 + 0.05
	if _squeezing:
		# Se puxando pela boca do duto: braços esticados para frente, um de cada vez,
		# cravando as garras; cabeça tremendo e boca escancarada.
		var pull := sin(_time * 11.0)
		arm_l.rotation.x = lerpf(arm_l.rotation.x, 2.6 + pull * 0.45, delta * 18.0)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, 2.6 - pull * 0.45, delta * 18.0)
		elbow_l.rotation.x = lerpf(elbow_l.rotation.x, 0.3 + maxf(pull, 0.0) * 0.9, delta * 18.0)
		elbow_r.rotation.x = lerpf(elbow_r.rotation.x, 0.3 + maxf(-pull, 0.0) * 0.9, delta * 18.0)
		torso.rotation.x = lerpf(torso.rotation.x, -0.2, delta * 8.0)
		jaw.rotation.x = lerpf(jaw.rotation.x, 0.65, delta * 8.0)
	elif state == S.DRAG:
		if drag_speed > 0.0:
			# Um braço para trás, segurando seu pé; o outro solto.
			arm_r.rotation.x = lerpf(arm_r.rotation.x, -0.75, delta * 8.0)
			arm_l.rotation.x = lerpf(arm_l.rotation.x, 0.4 - s * 0.2, delta * 6.0)
			torso.rotation.x = lerpf(torso.rotation.x, -0.6, delta * 6.0)
		else:
			# Cara a cara: as duas mãos subindo para o seu rosto, boca se abrindo demais.
			arm_l.rotation.x = lerpf(arm_l.rotation.x, 1.7 + sin(_time * 31.0) * 0.05, delta * 9.0)
			arm_r.rotation.x = lerpf(arm_r.rotation.x, 1.7 + sin(_time * 27.0) * 0.05, delta * 9.0)
			torso.rotation.x = lerpf(torso.rotation.x, -0.5, delta * 8.0)
			jaw.rotation.x = lerpf(jaw.rotation.x, 0.95, delta * 5.0)
	elif _door_hold > 0.0:
		# Esmurrando a porta com os dois braços, jogando o corpo.
		var b := absf(sin(_time * 9.0))
		arm_l.rotation.x = lerpf(arm_l.rotation.x, 1.5 + b * 1.3, delta * 20.0)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, 1.5 + (1.0 - b) * 1.3, delta * 20.0)
		torso.rotation.x = lerpf(torso.rotation.x, -0.35 - b * 0.35, delta * 16.0)
		jaw.rotation.x = lerpf(jaw.rotation.x, 0.6, delta * 8.0)
	elif state == S.LURK or notice > 0.0:
		# Imóvel de verdade: braços colados, coluna mais reta, queixo pendurado.
		arm_l.rotation.x = lerpf(arm_l.rotation.x, 0.22, delta * 3.0)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, 0.22, delta * 3.0)
		torso.rotation.x = lerpf(torso.rotation.x, -0.2, delta * 2.0)
		jaw.rotation.x = lerpf(jaw.rotation.x, 0.1 + notice * 0.5, delta * 6.0)
	elif _attack_t > 0.0:
		# Golpe em três tempos: arma (corpo recua, braço lá em cima), desce de uma vez jogando
		# o corpo todo, e fica pendurado um instante antes de se recompor.
		var k := 1.0 - _attack_t / ATTACK_TIME
		if k < 0.07:
			arm_r.rotation.x = lerpf(arm_r.rotation.x, 3.0, delta * 26.0)
			elbow_r.rotation.x = lerpf(elbow_r.rotation.x, 0.9, delta * 20.0)
			torso.rotation.x = lerpf(torso.rotation.x, -0.10, delta * 16.0)
		elif k < 0.5:
			arm_r.rotation.x = lerpf(arm_r.rotation.x, 0.35, delta * 24.0)
			elbow_r.rotation.x = lerpf(elbow_r.rotation.x, 0.1, delta * 20.0)
			torso.rotation.x = lerpf(torso.rotation.x, -0.88, delta * 18.0)
			torso.rotation.y = 0.45 * (1.0 - k)
		else:
			arm_r.rotation.x = lerpf(arm_r.rotation.x, 0.9, delta * 5.0)
			elbow_r.rotation.x = lerpf(elbow_r.rotation.x, 0.3, delta * 5.0)
			torso.rotation.x = lerpf(torso.rotation.x, -0.45, delta * 5.0)
		arm_l.rotation.x = lerpf(arm_l.rotation.x, 0.6, delta * 8.0)
		jaw.rotation.x = lerpf(jaw.rotation.x, 0.75, delta * 12.0)
	elif _prey_t > 0.0:
		# Olhando o cachorro caído: curvado, braço do golpe pendurado, boca entreaberta,
		# cabeça tremendo de leve.
		arm_r.rotation.x = lerpf(arm_r.rotation.x, 0.7, delta * 4.0)
		arm_l.rotation.x = lerpf(arm_l.rotation.x, 0.5, delta * 4.0)
		torso.rotation.x = lerpf(torso.rotation.x, -0.85, delta * 3.0)
		jaw.rotation.x = lerpf(jaw.rotation.x, 0.4 + sin(_time * 7.0) * 0.05, delta * 6.0)
	elif state == S.CHASE:
		# Braços esticados para frente, cotovelos abrindo, tremendo: querendo te agarrar.
		arm_l.rotation.x = lerpf(arm_l.rotation.x, 2.05 + sin(_time * 23.0) * 0.08, delta * 10.0)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, 1.95 + sin(_time * 19.0) * 0.08, delta * 10.0)
		elbow_l.rotation.x = lerpf(elbow_l.rotation.x, 0.15, delta * 8.0)
		elbow_r.rotation.x = lerpf(elbow_r.rotation.x, 0.2, delta * 8.0)
		torso.rotation.x = lerpf(torso.rotation.x, -0.55, delta * 4.0)  # se joga para frente
		jaw.rotation.x = lerpf(jaw.rotation.x, 0.68 + sin(_time * 31.0) * 0.05, delta * 9.0)  # boca escancarada, tremendo
	else:
		# Braços pendurados, balançando moles (o cotovelo atrasa o balanço).
		arm_l.rotation.x = lerpf(arm_l.rotation.x, -s * amp * 0.4 + 0.38, delta * 6.0)  # +0,38 compensa a corcunda
		arm_r.rotation.x = lerpf(arm_r.rotation.x, s * amp * 0.4 + 0.38, delta * 6.0)
		elbow_l.rotation.x = lerpf(elbow_l.rotation.x, 0.3 + maxf(-s, 0.0) * amp * 0.5, delta * 6.0)
		elbow_r.rotation.x = lerpf(elbow_r.rotation.x, 0.3 + maxf(s, 0.0) * amp * 0.5, delta * 6.0)
		torso.rotation.x = lerpf(torso.rotation.x, -0.38, delta * 3.0)
		jaw.rotation.x = 0.22 + sin(_time * 0.9) * 0.08                 # queixo mexendo devagar
	_animate_details(delta, amp, s)
	# Passos dele: pesados e arrastados.
	_step_acc += spd * delta
	if _step_acc > 0.9:
		_step_acc = 0.0
		_step_sound()


func _step_sound() -> void:
	if Sfx.indoors(global_position):
		_steps.stream = Sfx.streams[Sfx.pick("passo_dele")]
		_steps.pitch_scale = randf_range(0.88, 1.05)
	else:
		_steps.stream = Sfx.streams[Sfx.pick("passo_forte")]
		_steps.pitch_scale = randf_range(0.5, 0.65)
	_steps.play()


var _gait := 0.0   ## fase do passo
var _amp := 0.0    ## amplitude do passo (suavizada)
var _look := 0.0   ## para onde a cabeça está virada (0 = frente)

## Cabeça, dedos, cabelo e mortalha: valem para qualquer estado.
func _animate_details(delta: float, amp: float, s: float) -> void:
	# Cabeça torta; compensa a corcunda para olhar para frente e, de tempos em tempos, um
	# estalo seco para o outro lado (dois quadros, sem suavizar: é o que incomoda).
	var tick := fmod(_time, 4.7)
	var snap := 0.0
	if tick < 0.09:
		snap = -0.55
	elif tick < 0.17:
		snap = 0.30
	head_n.rotation.z = 0.22 + snap
	# Terror: tocaia (LURK) ou te notando (encarar antes do grito) entorta a cabeça.
	if state == S.LURK or notice > 0.0:
		head_n.rotation.z = lerpf(head_n.rotation.z, 0.55 if notice > 0.0 else 0.0, delta * 5.0)
	head_n.rotation.x = -torso.rotation.x * 0.72
	# Encara o jogador quando está vendo ele; procurando, varre o cômodo com a cabeça.
	var want := 0.0
	if player and is_instance_valid(player) and seen_ago() < 1.5:
		var l := to_local(player.global_position)
		want = clampf(atan2(-l.x, -l.z), -1.0, 1.0)
	elif state in [S.SEARCH, S.ROOM, S.INVESTIGATE]:
		want = sin(_time * 1.1) * 0.75
	_look = lerpf(_look, want, clampf(delta * 5.0, 0.0, 1.0))
	head_n.rotation.y = _look - torso.rotation.y
	var open := clampf(jaw.rotation.x, 0.0, 0.8)
	jaw_bone.rotation.x = -jaw.rotation.x - open * 0.55
	jaw_bone.position = Vector3(0, -open * 0.075, -open * 0.012)
	head_n.get_node("garganta").visible = open > 0.3
	# O halo cresce com a distância: de longe, no breu, os dois pontinhos ainda se leem depois
	# da resolução baixa e do filtro VHS (é o aviso de que ele está ali parado).
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		var dist := cam.global_position.distance_to(global_position)
		for h in _halos:
			h.scale = Vector3.ONE * clampf(dist / 4.0, 1.0, 2.8)
			# Afasta um pouco os dois, senão a 240 linhas viram um ponto só.
			h.position.x = signf(h.position.x) * 0.041 * clampf(dist / 4.0, 1.0, 2.4)
	# Dedos: mexem um a um, como se tateassem; na caçada abrem em garra.
	var hunting := state == S.CHASE or _attack_t > 0.0
	for i in _fingers.size():
		var f := _fingers[i]
		var rest: float = f.get_meta("rest")
		var curl := rest + 0.18 + sin(_time * 1.9 + i * 0.9) * 0.16
		if hunting:
			curl = rest - 0.30 + sin(_time * 17.0 + i * 1.7) * 0.10
		f.rotation.x = lerpf(f.rotation.x, curl, clampf(delta * 9.0, 0.0, 1.0))
		(f.get_meta("tip") as Node3D).rotation.x = 0.75 if hunting else 0.45
	for h in [hand_l, hand_r]:
		h.rotation.x = lerpf(h.rotation.x, -0.55 if hunting else 0.12, clampf(delta * 8.0, 0.0, 1.0))
	# Pano e cabelo atrasados em relação ao corpo: caem retos e balançam com o passo.
	hair.rotation.x = lerpf(hair.rotation.x, -torso.rotation.x - head_n.rotation.x - amp * 0.35, clampf(delta * 4.0, 0.0, 1.0))
	hair.rotation.z = lerpf(hair.rotation.z, -head_n.rotation.z * 0.8 + s * amp * 0.12, clampf(delta * 5.0, 0.0, 1.0))
	shroud.rotation.x = lerpf(shroud.rotation.x, -torso.rotation.x * 0.45 - amp * 0.25 + sin(_time * 1.3) * 0.015, clampf(delta * 4.0, 0.0, 1.0))
	shroud.rotation.z = lerpf(shroud.rotation.z, s * amp * 0.10, clampf(delta * 5.0, 0.0, 1.0))
	var sk := hips.get_node("saia") as Node3D
	sk.rotation.x = lerpf(sk.rotation.x, -amp * 0.22, clampf(delta * 4.0, 0.0, 1.0))
	sk.rotation.z = lerpf(sk.rotation.z, -s * amp * 0.10, clampf(delta * 5.0, 0.0, 1.0))
