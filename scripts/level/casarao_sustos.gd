class_name CasaraoSustos
extends Node
## Rodada 21: a casa mexe com o jogador quando o Corpo-Seco não está por perto.
##
##   1) luz falhando    → lâmpadas e lanterna falham quando ele chega perto (aviso honesto),
##                        e de vez em quando falham à toa (para você não confiar no aviso)
##   2) porta sozinha   → uma porta à sua frente range e abre devagar. No máximo 2 por partida
##   3) manequim        → o da costura vira e troca de lugar, só quando você não está vendo
##
## Regra do Nick: susto só vale se o jogador vê de verdade (raio sem parede) e tem som antes.

const F2 := Casarao.F2
const LUZ_PERTO := 7.0
## Paradas do manequim: posição e para onde olha (yaw; a frente dele é +Z).
const MANEQUIM := [
	[Vector3(-1.6, F2, -13.2), PI * 0.85],     # no lugar de sempre, mas virado para a porta
	[Vector3(0.5, F2, -12.45), PI],            # fim do corredor de cima, olhando o corredor
	[Vector3(2.5, 0.06, -17.4), -PI / 2.0],    # hall de baixo, de frente para a escada
	[Vector3(-1.6, F2, -13.2), 0.0],           # voltou para casa, como se nada tivesse acontecido
]

var casa: Casarao
var player: Player
var enemy: CorpoSeco
var etapa := -1                ## última parada do manequim (-1 = ainda não mexeu)
var portas := 0                ## quantas portas já abriram sozinhas
var _visto := false            ## já viu o manequim na parada atual
var _rangeu := false
var _tick := 0.0
var _lanterna := 2.2
var _falha := 0.0              ## segundos que faltam da falha atual da lanterna
var _falha_cd := 3.0
var _alarme_falso := 150.0
var _porta_cd := 120.0


func setup(c: Casarao, p: Player, e: CorpoSeco) -> void:
	casa = c
	player = p
	enemy = e
	_lanterna = p.flashlight.light_energy


func _process(delta: float) -> void:
	if player == null or enemy == null or enemy.state in [CorpoSeco.S.IDLE, CorpoSeco.S.DRAG]:
		if player:
			player.flashlight.light_energy = _lanterna
		return
	_luzes(delta)
	_tick -= delta
	_porta_cd -= delta
	if _tick > 0.0:
		return
	_tick = 0.2
	_manequim_tick()
	if _porta_cd <= 0.0 and portas < 2 and player.input_enabled and player.hidden_in == null:
		_porta_tick()


# --- 1) luz falhando ------------------------------------------------------------------------

func _luzes(delta: float) -> void:
	var ep := enemy.global_position
	var d := ep.distance_to(player.global_position)
	var perto := d < LUZ_PERTO and absf(ep.y - player.global_position.y) < 2.0
	if not enemy.frozen:
		for kit in [casa, casa.ala]:
			for b in (kit as LevelKit)._bulbs:
				if float(b.get_meta("base", 0.0)) > 0.0 and b.global_position.distance_to(ep) < LUZ_PERTO \
						and float(b.get_meta("next", 0.0)) > 1.0:
					b.set_meta("next", randf_range(0.2, 0.9))
	_falha = maxf(_falha - delta, 0.0)
	_falha_cd -= delta
	_alarme_falso -= delta
	# Na caçada a lanterna não falha: aí o jogador precisa enxergar por onde foge.
	if _falha_cd <= 0.0 and enemy.state != CorpoSeco.S.CHASE and not enemy.frozen:
		if perto:
			_falha = randf_range(0.15, 0.45)
			_falha_cd = randf_range(1.2, 3.5) * clampf(d / LUZ_PERTO, 0.4, 1.0)
		elif _alarme_falso <= 0.0:
			_falha = 0.5
			_falha_cd = 2.0
			_alarme_falso = randf_range(180.0, 320.0)
	var k := 1.0
	if _falha > 0.0:
		k = 0.15 if fmod(_falha, 0.11) < 0.06 else 0.7
	player.flashlight.light_energy = _lanterna * k


# --- 2) porta que abre sozinha ----------------------------------------------------------------

func _porta_tick() -> void:
	if enemy.global_position.distance_to(player.global_position) < 12.0 \
			or enemy.state not in [CorpoSeco.S.PATROL, CorpoSeco.S.ROOM, CorpoSeco.S.TASK]:
		return
	for d in casa.doors:
		if d.is_open or d._busy or d.locked_by != "":
			continue
		var c := d.global_position + Vector3.UP * 1.2
		var dist := c.distance_to(player.cam.global_position)
		if dist < 3.5 or dist > 9.0 or not _na_tela(c, 0.8):
			continue
		portas += 1
		_porta_cd = randf_range(240.0, 420.0)
		d.creep_open(player.global_position)
		return


# --- 3) manequim --------------------------------------------------------------------------------

func _manequim_tick() -> void:
	var m := casa.manequim
	if m == null or not is_instance_valid(m) or etapa >= MANEQUIM.size() - 1:
		return
	var at := m.global_position + Vector3.UP * 1.2
	var d := at.distance_to(player.cam.global_position)
	if d < 9.0 and _na_tela(at, 0.6):
		_visto = true
		return
	# O estalo de madeira vem antes de você ver, já no lugar novo.
	if etapa >= 1 and not _visto and not _rangeu and d < 8.0:
		_rangeu = true
		Sfx.play_at("ev_rangido_0", at, 0.0, 14.0)
	# Só anda depois de visto, com você longe e sem linha de visão nem para o lugar novo.
	if not _visto or d < 6.0:
		return
	var prox: Array = MANEQUIM[etapa + 1]
	var novo: Vector3 = prox[0] + Vector3.UP * 1.2
	if novo.distance_to(player.cam.global_position) < 5.0 or _livre(at) or _livre(novo):
		return
	etapa += 1
	_visto = false
	_rangeu = false
	m.global_position = prox[0]
	m.rotation.y = prox[1]


# --- visão do jogador -----------------------------------------------------------------------------

## Nada no caminho entre o olho do jogador e o ponto (parede ou porta).
func _livre(at: Vector3) -> bool:
	var eye := player.cam.global_position
	var to := at + (eye - at).normalized() * 0.45  # para antes do próprio objeto
	var q := PhysicsRayQueryParameters3D.create(eye, to, 1 | Door.LAYER)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _na_tela(at: Vector3, dot: float) -> bool:
	var dir := (at - player.cam.global_position).normalized()
	return (-player.cam.global_basis.z).dot(dir) > dot and _livre(at)
