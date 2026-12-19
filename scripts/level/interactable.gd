class_name Interactable
extends StaticBody3D
## Qualquer coisa que o jogador pode usar com E: itens, portas, esconderijos, saídas.
## O jogador procura este nó com um raycast na camada 4 ("interagivel").

signal used(player: Node)

## Texto mostrado quando o jogador olha para o objeto.
@export var prompt := "Usar"
## Função opcional que devolve o texto do prompt dinamicamente (ex.: "precisa de chave").
var prompt_func: Callable
## Só responde a clique do mouse (mirando), sem tecla [E] na tela. Ex.: trinco, fechadura.
var click_only := false


static func create(parent: Node3D, pos: Vector3, size: Vector3, prompt_text: String) -> Interactable:
	var it := Interactable.new()
	it.prompt = prompt_text
	it.collision_layer = 8  # camada 4
	it.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	it.add_child(cs)
	parent.add_child(it)
	it.global_position = pos
	return it


func get_prompt() -> String:
	return prompt_func.call() if prompt_func.is_valid() else prompt


func use(player: Node) -> void:
	used.emit(player)
