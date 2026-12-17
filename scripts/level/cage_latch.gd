class_name CageLatch
extends Node3D
## Trinco da jaula do porão. O jogador passa a mão pela grade e levanta a lingueta com o
## mouse: mexer para CIMA levanta, e ela cai sozinha (peso) se ele parar. No meio do curso
## a ferrugem trava um pouco (precisa empurrar mais). Chegando no topo, a porta abre.

signal opened

const GRAVITY := 0.22        ## quanto a lingueta cai por segundo sem força
const GAIN := 0.0028         ## quanto cada pixel de mouse para cima levanta
const STUCK_FROM := 0.45     ## trecho enferrujado (levanta mais devagar)
const STUCK_TO := 0.6

var bar: Node3D              ## pivô da lingueta (gira em X)
var hinge: Node3D            ## dobradiça da porta (gira em Y)
var door_col: CollisionShape3D
var interact: Interactable
var player: Player
var lift := 0.0
var done := false
var _was_stuck := false
var _creak_cd := 0.0


## Começa o minijogo: o jogador para de andar/olhar e o mouse passa a mexer no trinco.
func begin(p: Player) -> void:
	if done or player != null:
		return
	player = p
	p.input_enabled = false
	p.input_hook = _on_input
	Sfx.play("metal", -16.0)
	Game.say("Passo a mão pela grade e alcanço o trinco...\nMOUSE PARA CIMA levanta · botão direito solta")


func _on_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		# screen_relative: pixels reais da tela (relative vem escalado pela resolução baixa).
		var up := maxf(-(ev as InputEventMouseMotion).screen_relative.y, 0.0) * GAIN
		if lift > STUCK_FROM and lift < STUCK_TO:
			up *= 0.35  # ferrugem: precisa insistir
		lift = minf(lift + up, 1.0)
		if lift >= 1.0:
			_open()
	elif (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT) \
			or ev.is_action_pressed("pausa"):
		_release()


## Solta a mão sem abrir: a lingueta despenca e bate.
func _release() -> void:
	if player == null:
		return
	player.input_hook = Callable()
	player.input_enabled = true
	player = null
	if lift > 0.1:
		Sfx.play("metal", -10.0)
	lift = 0.0
	Game.say("")


func _process(delta: float) -> void:
	if done:
		return
	if player != null:
		lift = maxf(lift - GRAVITY * delta, 0.0)
		var stuck := lift > STUCK_FROM and lift < STUCK_TO
		_creak_cd -= delta
		if stuck and not _was_stuck:
			Sfx.play("porca", -8.0, 0.1)  # "tec" da ferrugem segurando
		if stuck and _creak_cd <= 0.0:
			_creak_cd = 0.5
			Sfx.play("ev_rangido_0", -18.0, 0.15)
		_was_stuck = stuck
		if lift >= 1.0:
			_open()
	bar.rotation.x = -lift * 1.25


func _open() -> void:
	done = true
	var p := player
	player = null
	p.input_hook = Callable()
	p.input_enabled = true
	bar.rotation.x = -1.25
	Sfx.play("clique", -2.0)
	Sfx.play("ev_rangido_1", -4.0)
	door_col.set_deferred("disabled", true)
	if interact:
		interact.queue_free()
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(hinge, "rotation:y", 1.75, 1.6)
	Game.say("Abriu. Devagar...")
	opened.emit()


## Para testes automáticos.
func force_open(p: Player) -> void:
	begin(p)
	lift = 1.0
	_open()
