class_name CageLatch
extends Node3D
## Trinco da jaula do porão. Sem tecla na tela: o jogador mira e CLICA no trinco, a câmera
## aproxima, e com o botão SEGURADO ele arrasta o mouse para cima levantando a lingueta.
## Soltou o botão no meio: a lingueta despenca (dá para tentar de novo). No meio do curso a
## ferrugem trava um pouco. Botão direito sai do zoom.

signal opened

const GAIN := 0.0028         ## quanto cada pixel de mouse para cima levanta
const SAG := 0.08            ## segurando parado, ela desce devagar (peso)
const STUCK_FROM := 0.45     ## trecho enferrujado (levanta mais devagar)
const STUCK_TO := 0.6

var bar: Node3D              ## pivô da lingueta (gira em X)
var hinge: Node3D            ## dobradiça da porta (gira em Y)
var door_col: CollisionShape3D
var interact: Interactable
var player: Player
var lift := 0.0
var holding := false
var done := false
var _falling := false
var _was_stuck := false
var _creak_cd := 0.0


## Clicou no trinco: zoom e o mouse passa a mexer nele.
func begin(p: Player) -> void:
	if done or player != null:
		return
	player = p
	p.input_enabled = false
	p.input_hook = _on_input
	p.zoom_to(bar.global_position + bar.global_basis.z * 0.12, 32.0)
	holding = Input.is_action_pressed("atirar")  # o clique que abriu o zoom já segura
	Game.say("")


func _on_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and holding and not _falling:
		# screen_relative: pixels reais da tela (relative vem escalado pela resolução baixa).
		var up := maxf(-(ev as InputEventMouseMotion).screen_relative.y, 0.0) * GAIN
		if lift > STUCK_FROM and lift < STUCK_TO:
			up *= 0.35  # ferrugem: precisa insistir
		lift = minf(lift + up, 1.0)
		if lift >= 1.0:
			_open()
	elif ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		holding = ev.pressed
		if not holding and lift > 0.05:
			_drop()
	elif ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_leave()


## Soltou no meio: a lingueta cai de volta e bate no gancho.
func _drop() -> void:
	_falling = true
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "lift", 0.0, 0.18 + lift * 0.12)
	tw.tween_callback(func() -> void:
		_falling = false
		Sfx.play("metal", -9.0))


## Sai do zoom sem abrir.
func _leave() -> void:
	if player == null:
		return
	player.input_hook = Callable()
	player.input_enabled = true
	player.zoom_reset()
	player = null
	holding = false
	if lift > 0.05:
		_drop()


func _process(delta: float) -> void:
	if done:
		return
	if player != null and holding and not _falling:
		lift = maxf(lift - SAG * delta, 0.0)
		var stuck := lift > STUCK_FROM and lift < STUCK_TO
		_creak_cd -= delta
		if stuck and not _was_stuck:
			Sfx.play("porca", -8.0, 0.1)  # "tec" da ferrugem segurando
		if stuck and _creak_cd <= 0.0:
			_creak_cd = 0.5
			Sfx.play("ev_rangido_0", -18.0, 0.15)
		_was_stuck = stuck
	bar.rotation.x = -lift * 1.25


func _open() -> void:
	done = true
	var p := player
	player = null
	holding = false
	p.input_hook = Callable()
	p.input_enabled = true
	p.zoom_reset(0.6)
	bar.rotation.x = -1.25
	Sfx.play("clique", -2.0)
	Sfx.play("ev_rangido_1", -4.0)
	door_col.set_deferred("disabled", true)
	if interact:
		interact.queue_free()
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.3)
	tw.tween_property(hinge, "rotation:y", 1.75, 1.6)
	opened.emit()


## Para testes automáticos.
func force_open(p: Player) -> void:
	begin(p)
	lift = 1.0
	_open()
