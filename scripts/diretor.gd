class_name Diretor
extends Node
## Diretor de tensão: decide PARA ONDE o Corpo-Seco vai quando ninguém o chamou.
##
## Ele não teletransporta nem conta ao monstro onde o jogador está. Só troca o sorteio cego de
## cômodos por um sorteio com intenção:
##   calmaria longa  → a próxima parada é num cômodo VIZINHO ao do jogador, ou uma tocaia
##   fim de caçada   → folga: a próxima parada é longe, para o jogador respirar
##   resto do tempo  → sorteio normal
## O jogo assusta mais quando alterna os três do que quando a pressão é constante.

const PERTO := 9.0          ## até aqui (mesmo andar) o jogador "sente" ele: zera a calmaria
const FOLGA := 30.0         ## segundos de folga depois de uma caçada
const CALMA_MAX := 80.0     ## calmaria que o diretor tolera na 1ª noite

var enemy: CorpoSeco
var player: Player
var calma := 0.0            ## segundos desde a última vez que ele esteve perto
var folga := 0.0
var _tocaia_cd := 60.0      ## não repete tocaia em seguida (vira rotina e perde a graça)
var _last_state := -1


func setup(e: CorpoSeco, p: Player) -> void:
	enemy = e
	player = p
	e.diretor = self


func _physics_process(delta: float) -> void:
	if enemy == null or player == null or enemy.frozen or enemy.state == CorpoSeco.S.IDLE:
		return
	folga = maxf(folga - delta, 0.0)
	_tocaia_cd = maxf(_tocaia_cd - delta, 0.0)
	var s := enemy.state
	if _last_state == CorpoSeco.S.SEARCH and s == CorpoSeco.S.PATROL and enemy.seen_ago() < 45.0:
		folga = FOLGA  # desistiu de te procurar depois de uma caçada
	_last_state = s
	if s in [CorpoSeco.S.CHASE, CorpoSeco.S.DRAG] or _dist() < PERTO:
		calma = 0.0
	else:
		calma += delta


## Está calmo demais: hora de aparecer por perto.
func entediado() -> bool:
	return folga <= 0.0 and calma > calma_max()


## O alvo escolhido ainda serve? (o jogador andou e ele estava indo para o lado errado)
func alvo_perto(at: Vector3) -> bool:
	var pp := player.global_position
	return absf(at.y - pp.y) < 1.6 and Vector2(at.x - pp.x, at.z - pp.z).length() < 14.0


func calma_max() -> float:
	return maxf(CALMA_MAX - 8.0 * enemy.raiva(), 40.0)


## Distância no mesmo andar (outro andar = longe).
func _dist() -> float:
	var d := player.global_position - enemy.global_position
	return INF if absf(d.y) > 2.0 else Vector2(d.x, d.z).length()


## Escolhe a próxima parada. Devolve {"pos", "tocaia"}.
func proxima_parada(points: Array[Vector3], from: Vector3) -> Dictionary:
	var longe: Array[Vector3] = []
	var vizinho: Array[Vector3] = []
	var pp := player.global_position
	var casa := get_tree().get_first_node_in_group("casarao") as Casarao
	var meu := casa.room_at(pp) if casa else Rect2()
	for p in points:
		if p.distance_to(from) <= 4.0:
			continue  # nunca o cômodo de onde acabou de sair
		var d := Vector2(p.x - pp.x, p.z - pp.z).length()
		var andar := absf(p.y - pp.y) < 1.6
		if not andar or d > 14.0:
			longe.append(p)
		elif d > 4.5 and not (meu.has_area() and meu.has_point(Vector2(p.x, p.z))):
			vizinho.append(p)
	if folga > 0.0 and not longe.is_empty():
		return {"pos": longe.pick_random(), "tocaia": false}
	if entediado() and not vizinho.is_empty():
		# Os mais próximos, mas não sempre o mesmo.
		vizinho.sort_custom(func(a, b): return a.distance_squared_to(pp) < b.distance_squared_to(pp))
		vizinho.resize(mini(vizinho.size(), 3))
		var t := _tocaia_cd <= 0.0 and randf() < 0.45
		if t:
			_tocaia_cd = randf_range(120.0, 200.0)
		return {"pos": vizinho.pick_random(), "tocaia": t}
	var todos := points.filter(func(p): return p.distance_to(from) > 4.0)
	return {"pos": (todos if not todos.is_empty() else points).pick_random(), "tocaia": false}
