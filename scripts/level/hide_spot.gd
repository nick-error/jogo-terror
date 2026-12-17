class_name HideSpot
extends Interactable
## Esconderijo (guarda-roupa, caixa d'água...). Se o Corpo-Seco não te viu entrar,
## ele não te encontra. Se viu (até 1,5 s antes), ele te arranca de lá.

const SEEN_GRACE_MS := 1500

var inside_pos: Vector3
var exit_pos: Vector3
var occupant: Player = null
## Decidido no momento em que o jogador entra.
var seen_entering := false
## Altura do olho lá dentro (em pé no armário ~1,0; deitado no baú bem baixo).
var eye_height := 1.0
## Para onde ele fica olhando lá dentro (NAN = mantém).
var look_yaw := NAN


func _init() -> void:
	prompt = "Esconder"


static func make(parent: Node3D, pos: Vector3, size: Vector3, inside: Vector3, exit_at: Vector3, label := "Esconder") -> HideSpot:
	var h := HideSpot.new()
	h.prompt = label
	h.collision_layer = 8
	h.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	h.add_child(cs)
	parent.add_child(h)
	h.global_position = pos
	h.inside_pos = inside
	h.exit_pos = exit_at
	return h


func use(player: Node) -> void:
	var p := player as Player
	occupant = p
	seen_entering = Time.get_ticks_msec() - p.last_seen_by_enemy < SEEN_GRACE_MS
	Sfx.play("madeira", -14.0)
	p.enter_hide(self)
	used.emit(player)


func exit(p: Player) -> void:
	occupant = null
	Sfx.play("madeira", -14.0)
	p.exit_hide(exit_pos)
