class_name CreditsView
extends Control
## Créditos e licenças. As licenças das fontes, dos sons e do Godot exigem este aviso dentro
## do jogo; o texto completo do Godot e das bibliotecas vem do próprio motor.

signal closed

const TEXT := """CORPO-SECO

Um jogo de Nick
Programação, imagens e sons feitos com ajuda de IA (Claude)

SONS DE TERCEIROS
Latido, ganido e gemido: derivados do Barkopedia (ArlingtonCL2, Hugging Face), licença MIT

FONTES
Rubik Distressed: © 2020 The Rubik Filtered Project Authors, SIL Open Font License 1.1
Caveat: © 2014 The Caveat Project Authors, SIL Open Font License 1.1
VT323: © 2011 The VT323 Project Authors, SIL Open Font License 1.1
Special Elite: Astigmatic, Apache License 2.0

MOTOR
Godot Engine

O Corpo-Seco é uma lenda do folclore brasileiro.
Pessoas e lugares deste jogo são inventados."""

var _text: RichTextLabel


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.93)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_text = RichTextLabel.new()
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.offset_left = 140
	_text.offset_right = -140
	_text.offset_top = 50
	_text.offset_bottom = -90
	_text.add_theme_font_override("normal_font", UiTheme.TYPE)
	_text.add_theme_color_override("default_color", UiTheme.BONE)
	add_child(_text)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.offset_left += 132
	row.offset_top -= 30
	row.offset_bottom -= 30
	row.add_theme_constant_override("separation", 30)
	add_child(row)
	row.add_child(UiTheme.button("Voltar", close, 24))
	row.add_child(UiTheme.button("Licenças completas", _licenses, 24))


func open() -> void:
	_text.text = TEXT
	_text.add_theme_font_size_override("normal_font_size", 19)
	_text.scroll_to_line(0)
	visible = true
	UiTheme.focus_first(self)


func close() -> void:
	visible = false
	closed.emit()


func back() -> bool:
	if not visible:
		return false
	close()
	return true


func _licenses() -> void:
	var out := PackedStringArray(["GODOT ENGINE\n", Engine.get_license_text(), "\nBIBLIOTECAS USADAS PELO MOTOR\n"])
	for c in Engine.get_copyright_info():
		out.append(c.name)
		for p in c.parts:
			for who in p.copyright:
				out.append("  © " + who)
			out.append("  Licença: " + p.license)
	out.append("\nTEXTO DAS LICENÇAS\n")
	var lic := Engine.get_license_info()
	for k in lic:
		out.append(k + "\n\n" + lic[k] + "\n")
	for f in ["OFL-RubikDistressed", "OFL-Caveat", "OFL-VT323", "LICENSE-SpecialElite"]:
		out.append(f + "\n\n" + FileAccess.get_file_as_string("res://assets/fonts/%s.txt" % f) + "\n")
	out.append("SONS (BARKOPEDIA)\n\n" + FileAccess.get_file_as_string("res://assets/audio/CREDITOS.txt"))
	_text.add_theme_font_size_override("normal_font_size", 14)
	_text.text = "\n".join(out)
	_text.scroll_to_line(0)
