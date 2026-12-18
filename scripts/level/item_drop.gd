class_name ItemDrop
extends RefCounted
## Item largado no chão pelo jogador (menu rápido, tecla G). Largar não faz barulho
## para o Corpo-Seco. O item vira um Interactable comum: [E] pega de volta.

## Aparência genérica de cada item: tamanho da caixinha e cor.
const LOOK := {
	"chave_caminhonete": [Vector3(0.08, 0.02, 0.04), Color(0.75, 0.68, 0.35)],
	"galao": [Vector3(0.28, 0.34, 0.16), Color(0.65, 0.12, 0.08)],
	"alicate": [Vector3(0.22, 0.03, 0.07), Color(0.75, 0.2, 0.15)],
	"grampo": [Vector3(0.07, 0.01, 0.02), Color(0.2, 0.2, 0.22)],
	"pe_de_cabra": [Vector3(0.7, 0.04, 0.05), Color(0.5, 0.12, 0.1)],
	"corda": [Vector3(0.25, 0.1, 0.25), Color(0.6, 0.5, 0.32)],
	"chave_ferrugem": [Vector3(0.09, 0.02, 0.04), Color(0.45, 0.25, 0.12)],
	"chave_fenda": [Vector3(0.18, 0.025, 0.025), Color(0.85, 0.65, 0.1)],
	"chave_porta": [Vector3(0.14, 0.03, 0.05), Color(0.55, 0.45, 0.25)],
}


static func spawn(parent: Node3D, id: String, pos: Vector3, yaw := 0.0) -> Interactable:
	var look: Array = LOOK.get(id, [Vector3(0.15, 0.08, 0.1), Color(0.5, 0.5, 0.5)])
	var size: Vector3 = look[0]
	var it := Interactable.create(parent, pos + Vector3(0, size.y / 2.0, 0),
		size + Vector3(0.25, 0.25, 0.25), "Pegar " + Game.ITEM_NAMES.get(id, id).to_lower())
	it.rotation.y = yaw
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	# Leve brilho (como os outros itens) para achar de volta com a lanterna.
	mi.material_override = Tex.mat("liso", Vector2.ONE, look[1], 0.35)
	it.add_child(mi)
	it.used.connect(func(_p):
		if not Game.give_item(id):
			return
		Sfx.play("pegar", -6.0)
		it.queue_free())
	return it
