class_name ItemDrop
extends RefCounted
## Item largado no chão pelo jogador (menu rápido, tecla G). Largar não faz barulho
## para o Corpo-Seco. O item vira um Interactable comum: [E] pega de volta.

## O modelo de cada item vem de ItemModels (o mesmo de quando ele estava no mapa).


## Térreo do casarão (e alas): o piso que se vê fica 6 cm acima do chão que segura
## (Casarao._floors). Item largado na colisão ficava enterrado no piso e "sumia".
const HOUSE := Rect2(-22.5, -28.5, 45.0, 17.0)
const GROUND_FLOOR_TOP := 0.06


static func spawn(parent: Node3D, id: String, pos: Vector3, yaw := 0.0) -> Interactable:
	if absf(pos.y) < 0.03 and HOUSE.has_point(Vector2(pos.x, pos.z)):
		pos.y = GROUND_FLOOR_TOP
	var size := ItemModels.size_of(id)
	var it := Interactable.create(parent, pos + Vector3(0, size.y / 2.0, 0),
		size + Vector3(0.25, 0.25, 0.25), "Pegar " + Game.ITEM_NAMES.get(id, id).to_lower())
	it.rotation.y = yaw
	it.set_meta("id", id)
	it.add_to_group("item_drop")  # o main traz junto os largados no cativeiro
	var holder := Node3D.new()
	it.add_child(holder)
	holder.position.y = -size.y / 2.0
	ItemModels.build(id, holder)
	ItemModels.sparkle(holder, size)  # largado no chão também brilha (pedido do Nick)
	SaveGame.tag(it, id, pos)
	it.used.connect(func(_p):
		if Game.has_item(id):  # não empilha: pegar o 2º sumia com ele
			Game.notice.emit("Já tenho: " + Game.ITEM_NAMES.get(id, id))
			return
		if not Game.give_item(id):
			return
		Sfx.play("pegar", -6.0)
		it.queue_free())
	return it
