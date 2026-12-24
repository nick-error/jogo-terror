extends Node
## Sons do jogo. Autoload "Sfx".
## - assets/audio/fx: efeitos de gravações reais (CC0), feitos por tools/audio.
## - assets/audio/musica: trilhas, ambiências e sustos orquestrais (idem).
## - O resto (motor, troca do pneu, passos na terra, coração...) é sintetizado aqui.
## Um som pode ter variações: "papel_0", "papel_1"... Pedir "papel" sorteia uma, sem repetir
## a última. Fontes e licenças em assets/audio/CREDITOS.txt.

const RATE := 22050
const FX_DIR := "res://assets/audio/fx/"
const MUSIC_DIR := "res://assets/audio/musica/"

const MUSIC := ["musica_menu", "musica", "perseguicao", "tensao"]
const AMBIENCE := ["amb_externo", "amb_interno", "amb_cativeiro"]
## Nomes genéricos antigos, ainda aceitos.
const ALIAS := {"madeira": "armario"}

## Sons que vão no bus "Grito": o resto toca 9 dB abaixo, e é assim que eles sobressaem
## (o grito já bate no teto digital, não dá para simplesmente subir o volume dele).
## Saem no bus Grito (direto no Master, sem os -9 dB do Mundo). O tiro entrou na rodada 25
## (Nick, 24/12: "quero o som da arma mais forte, está muito baixo").
const LOUD := ["visto_0", "visto_1", "visto_2", "latido", "tiro"]
const WORLD_DB := -9.0
const SCREAMS := 3  ## variações do grito "ele te viu"

## Acústica de cada lugar (eco dos efeitos): tamanho, abafamento, quanto de eco.
const ROOMS := {
	"fora": [0.2, 0.9, 0.0],
	"casa": [0.35, 0.65, 0.24],
	"cativeiro": [0.25, 0.7, 0.28],
	"duto": [0.3, 0.15, 0.50],
	"porao": [0.72, 0.4, 0.45],
}

## Tocou um som pontual (as legendas de sons escutam). Sem posição: pos = Vector3.INF.
signal played(snd: String, pos: Vector3, max_dist: float)

var streams := {}
## Nó do mundo 3D onde os sons posicionais são criados (definido pelo main.gd).
var world_root: Node3D

## Função (Vector3) -> bool que diz se um ponto está dentro da casa (definida pelo main.gd).
var indoor_test := Callable()

var _variants := {}  # nome base → quantas variações existem
var _last := {}      # nome base → última variação sorteada
var _reverb: AudioEffectReverb
var _room := "fora"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Limitador no Master: permite gritos bem altos sem clipar (distorção digital feia).
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		lim.pre_gain_db = 0.0
		AudioServer.add_bus_effect(0, lim)
	_make_buses()
	var t := Time.get_ticks_msec()
	_load_dir(FX_DIR)
	_load_dir(MUSIC_DIR)
	for nm: String in MUSIC + AMBIENCE:
		(streams[nm] as AudioStreamOggVorbis).loop = true
	# O grito é o áudio que o Nick mandou, saturado até o teto e com o fim emendado para
	# repetir. As 3 variações são o mesmo grito em tons levemente diferentes.
	for k in SCREAMS:
		streams["visto_%d" % k] = load("res://assets/audio/grito_%d.wav" % k)
	for nm: String in ["latido", "ganido", "gemido"]:
		streams[nm] = load("res://assets/audio/%s.wav" % nm)
	streams["caixinha"] = load("res://assets/audio/caixinha.wav")  # quarto do bebê, toca uma vez
	streams["badalo"] = load("res://assets/audio/badalo.wav")      # relógio de pêndulo
	# Sintetizados. Seed fixa: soam sempre iguais.
	seed(1998)
	for i in 4:
		streams["passo_%d" % i] = _make(_footstep(false, 100 + i))
		streams["passo_forte_%d" % i] = _make(_footstep(true, 200 + i))
	streams["clique"] = _make(_click())
	streams["coracao"] = _make(_heartbeat(), true)
	streams["exaustor"] = _make(_loopify(_fan_hum()), true)
	streams["motor_loop"] = _make(_engine_loop(), true)
	streams["pneu"] = _make(_tire_burst())
	streams["catraca"] = _make(_ratchet(false))
	streams["catraca_aperta"] = _make(_ratchet(true))
	streams["macaco"] = _make(_jack_pump())
	streams["macaco_desce"] = _make(_jack_release())
	streams["porca"] = _make(_nut_tink())
	streams["lampada"] = _make(_bulb_flicker())
	streams["choque"] = _make(_zap())
	streams["disjuntor"] = _make(_breaker())
	for i in 3:
		streams["voz%d" % i] = _make(_voice(40 + i))
	randomize()
	_index_variants()
	print("Sfx: %d sons prontos em %d ms" % [streams.size(), Time.get_ticks_msec() - t])


## O som existe, com ou sem variações (_0, _1...)?
func has_any(base: String) -> bool:
	return streams.has(base) or streams.has(base + "_0")


func _load_dir(dir: String) -> void:
	for f in ResourceLoader.list_directory(dir):  # funciona também no jogo exportado
		if f.get_extension() in ["wav", "ogg"]:
			streams[f.get_basename()] = load(dir + f)


## Conta as variações ("papel_0", "papel_1"...) e faz o nome base ("papel") existir também.
func _index_variants() -> void:
	for nm: String in streams.keys():
		var cut := nm.rfind("_")
		if cut > 0 and nm.substr(cut + 1).is_valid_int():
			var base := nm.left(cut)
			_variants[base] = int(_variants.get(base, 0)) + 1
	for base: String in _variants:
		if not streams.has(base):
			streams[base] = streams[base + "_0"]
	for old: String in ALIAS:
		_variants[old] = _variants[ALIAS[old]]
		for i in int(_variants[old]):
			streams["%s_%d" % [old, i]] = streams["%s_%d" % [ALIAS[old], i]]
		streams[old] = streams[old + "_0"]


## Sorteia uma das variações de um som ("passo" → "passo_0".."passo_3"), nunca a mesma duas
## vezes seguidas. Som sem variações volta como veio.
func pick(base: String) -> String:
	var n := int(_variants.get(base, 0))
	if n == 0:
		return base
	var k := randi() % n
	if n > 1 and k == int(_last.get(base, -1)):
		k = (k + 1 + randi() % (n - 1)) % n
	_last[base] = k
	return "%s_%d" % [base, k]


## Buses: Efeitos (com eco do lugar), Ambiente e Musica descem para Mundo; Mundo e Grito
## vão para o Master. Parede e Andar abafam o que vem de outro cômodo ou de outro andar.
func _make_buses() -> void:
	if AudioServer.get_bus_index("Mundo") != -1:
		return
	for nm: String in ["Mundo", "Grito", "Efeitos", "Ambiente", "Musica", "Parede", "Andar"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, nm)
		AudioServer.set_bus_send(i, "Master" if nm in ["Mundo", "Grito"] else
			("Efeitos" if nm in ["Parede", "Andar"] else "Mundo"))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Mundo"), WORLD_DB)
	_reverb = AudioEffectReverb.new()
	_reverb.dry = 1.0
	_reverb.wet = 0.0
	_reverb.hipass = 0.15  # sem eco nos graves (embolava)
	_reverb.predelay_feedback = 0.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Efeitos"), _reverb)
	for w: Array in [["Parede", 1500.0, -2.0], ["Andar", 750.0, -3.0]]:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = w[1]
		lp.db = AudioEffectFilter.FILTER_12DB
		var bi := AudioServer.get_bus_index(w[0])
		AudioServer.add_bus_effect(bi, lp)
		AudioServer.set_bus_volume_db(bi, w[2])


## Diz em que lugar o jogador está (chave de ROOMS); o eco desliza até o do lugar novo.
func set_room(room: String, delta: float) -> void:
	_room = room
	var r: Array = ROOMS[room]
	_reverb.room_size = move_toward(_reverb.room_size, r[0], delta)
	_reverb.damping = move_toward(_reverb.damping, r[1], delta)
	_reverb.wet = move_toward(_reverb.wet, r[2], delta * 0.5)


func indoors(pos: Vector3) -> bool:
	return indoor_test.is_valid() and indoor_test.call(pos)


## Nome do som de passo para o chão de onde o jogador está ("passo" ou "passo_forte").
func step_for(base: String) -> String:
	match _room:
		"casa", "cativeiro":
			return base.replace("passo", "passo_madeira")
		"porao":
			return base.replace("passo", "passo_cimento")
	return base  # terra; no duto também (o passo metálico repetido cansava)


func bus_for(snd: String) -> StringName:
	if snd in LOUD:
		return &"Grito"
	if snd in MUSIC:
		return &"Musica"
	if snd in AMBIENCE:
		return &"Ambiente"
	return &"Efeitos"


## Bus de um som que sai de `pos`: abafado se tem parede, porta fechada ou piso no caminho
## até o ouvido do jogador.
func bus_at(pos: Vector3) -> StringName:
	if world_root == null or not world_root.is_inside_tree():
		return &"Efeitos"
	var cam := world_root.get_viewport().get_camera_3d()
	if cam == null:
		return &"Efeitos"
	var ear := cam.global_position
	# Camadas do cenário e das portas. O raio pode bater na própria porta ou no móvel que
	# fez o som: só conta como parede o que estiver longe dele.
	var q := PhysicsRayQueryParameters3D.create(ear, pos, 1 | Door.LAYER)
	var hit := world_root.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit.position as Vector3).distance_to(pos) < 0.7:
		return &"Efeitos"
	return &"Andar" if absf(ear.y - 1.6 - pos.y) > 2.4 else &"Parede"


## Toca um som "na cabeça" do jogador (sem posição).
var _duck_tw: Tween

## Abaixa o resto (bus Mundo) por um instante e volta devagar: o tiro sobressai sem
## "sumir" com a casa (Nick pediu para não abaixar muito o som ao redor).
func duck_world(db: float, back: float) -> void:
	var i := AudioServer.get_bus_index("Mundo")
	if i == -1:
		return
	if _duck_tw:
		_duck_tw.kill()
	AudioServer.set_bus_volume_db(i, WORLD_DB - db)
	_duck_tw = create_tween()
	_duck_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_duck_tw.tween_interval(0.15)
	_duck_tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(i, v), WORLD_DB - db, WORLD_DB, back)


func play(snd: String, volume_db := 0.0, pitch_var := 0.08) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[pick(snd)]
	p.bus = bus_for(snd)
	p.volume_db = -80.0 if Game.restoring else volume_db  # refazendo uma partida salva: mudo
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	if not Game.restoring:
		played.emit(snd, Vector3.INF, 0.0)
	return p


## Toca um som no espaço 3D (precisa do world_root). `top` é o volume máximo de perto, em dB.
func play_at(snd: String, pos: Vector3, volume_db := 0.0, max_dist := 40.0, unit := 4.0, top := 3.0) -> void:
	if Game.restoring:
		return
	if world_root == null:
		play(snd, volume_db)
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[pick(snd)]
	p.bus = bus_for(snd) if snd in LOUD else bus_at(pos)
	p.volume_db = volume_db
	p.max_distance = max_dist
	p.unit_size = unit
	p.max_db = top
	p.pitch_scale = 1.0 + randf_range(-0.08, 0.08)
	world_root.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)
	played.emit(snd, pos, max_dist)


func loop(snd: String, volume_db := 0.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[snd]
	p.bus = bus_for(snd)
	p.volume_db = volume_db
	add_child(p)
	p.play()
	return p


# --- síntese -------------------------------------------------------------------

func _make(samples: PackedFloat32Array, looped := false) -> AudioStreamWAV:
	var n := samples.size()
	var data := samples
	if looped:
		# O Godot interpola entre amostras vizinhas; no ponto do loop ele lia além do fim
		# (silêncio) e soltava um estalo a cada volta. Copiamos o começo depois do fim
		# (só para a interpolação) e o loop continua terminando em `n`.
		data = samples.duplicate()
		data.append_array(samples.slice(0, 64))
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w


## Fecha um loop sem emenda: os últimos 0,5 s são misturados (crossfade) com o começo.
## Sem isso, o fim e o começo do loop não batem e sai um estalo a cada volta.
func _loopify(b: PackedFloat32Array) -> PackedFloat32Array:
	var f := int(0.5 * RATE)
	var n := b.size()
	var out := b.slice(0, n - f)
	for j in f:
		var a := float(j) / f
		out[j] = b[j] * a + b[n - f + j] * (1.0 - a)
	return out


## Exaustor do duto (rodada 16): zumbido grave do motor + chiado de ar das pás, contínuo
## (sem pulsar: o Nick não gosta de sons que ficam "batendo").
func _fan_hum() -> PackedFloat32Array:
	var b := _buf(4.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var air := 0.0
	var air2 := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := rng.randf_range(-1.0, 1.0)
		air += 0.08 * (n - air)       # chiado de ar (passa-baixa)
		air2 += 0.01 * (air - air2)   # ronco grave do ar
		var motor := 0.22 * sin(TAU * 50.0 * t) + 0.1 * sin(TAU * 100.0 * t) + 0.05 * sin(TAU * 150.0 * t + 0.7)
		b[i] = motor * 0.6 + air * 0.55 + air2 * 2.2
	return b


func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


## Filtro passa-baixa de um polo: quanto menor `k` (0..1), mais abafado.
func _lowpass(b: PackedFloat32Array, k: float) -> PackedFloat32Array:
	var y := 0.0
	for i in b.size():
		y += k * (b[i] - y)
		b[i] = y
	return b


func _click() -> PackedFloat32Array:
	var b := _buf(0.06)
	for i in b.size():
		b[i] = randf_range(-1, 1) * exp(-float(i) / RATE * 120.0) * 0.6
	return b


## Eventos soltos do ambiente: volume, tom e posição sorteados, para nunca repetir igual.
const EVENTOS_EXTERNOS := ["ev_grilo", "ev_sapo", "ev_coruja", "ev_cachorro", "ev_galho"]
const EVENTOS_INTERNOS := ["ev_rangido", "ev_rangido", "ev_estalo", "ev_baque_longe"]


## Coração: "tum-tá" grave. O segundo e o terceiro harmônico fazem ele aparecer também em
## caixa de notebook, que não toca 55 Hz.
func _heartbeat() -> PackedFloat32Array:
	var b := _buf(0.8)
	for i in b.size():
		var t := float(i) / RATE
		var v := 0.0
		for beat: Array in [[0.0, 55.0, 1.0], [0.22, 50.0, 0.7]]:
			var u: float = t - beat[0]
			if u > 0.0:
				var w: float = u * TAU * beat[1]
				v += (sin(w) + 0.45 * sin(w * 2.0) + 0.25 * sin(w * 3.0)) * exp(-u * 24.0) * minf(u * 300.0, 1.0) * beat[2]
		b[i] = tanh(v * 1.1) * 0.8
	return b


func _engine_loop() -> PackedFloat32Array:
	# Loop do motor SEM emenda. A versão antiga estalava a cada volta do loop (o filtro
	# começava do zero e o ruído do fim não batia com o do começo): com o pitch subindo
	# ao acelerar, o estalo vinha a cada 1,2-2,8 s. Agora:
	#  - tudo que é periódico tem número inteiro de ciclos em 2 s (32 Hz, 4 Hz);
	#  - o ruído é filtrado "em círculo": passa duas vezes e fica a 2ª volta, então o
	#    estado do filtro no fim é o mesmo do começo.
	var dur := 2.0
	var n := int(dur * RATE)
	var noise := PackedFloat32Array()
	noise.resize(n)
	for i in n:
		noise[i] = randf_range(-1, 1)
	var y := 0.0
	var y2 := 0.0
	var filt := PackedFloat32Array()
	filt.resize(n)
	for rep in 2:
		for i in n:
			y += 0.05 * (noise[i] - y)
			y2 += 0.05 * (y - y2)
			if rep == 1:
				filt[i] = y2
	var b := _buf(dur)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for k in range(1, 9):  # harmônicos de 32 Hz (ronco), caindo de volume
			v += sin(TAU * 32.0 * k * t + k * 0.7) / pow(k, 1.3)
		var throb := 0.85 + 0.15 * sin(TAU * 4.0 * t)  # "batida" dos cilindros
		b[i] = (v * 0.2 + filt[i] * 2.4) * throb * 0.75  # mais grave e encorpado
	return b


## Filtro passa-faixa ressonante (state-variable). `f` em Hz, `q` maior = mais estreito.
## Usado para dar "voz" ao ruído (formantes de grito).
func _bandpass(b: PackedFloat32Array, f_start: float, f_end: float, q: float) -> PackedFloat32Array:
	var low := 0.0
	var band := 0.0
	var out := PackedFloat32Array()
	out.resize(b.size())
	for i in b.size():
		var f := lerpf(f_start, f_end, float(i) / b.size())
		var k := 2.0 * sin(PI * f / RATE)
		low += k * band
		var high := b[i] - low - band / q
		band += k * high
		out[i] = band
	return out


## Murmúrio de voz sem palavras (estilo "fala" de jogo antigo): pulsos glotais (serra) +
## sopro passando por dois formantes (filtros passa-banda) que mudam de vogal a cada
## sílaba. A mesma voz é tocada mais aguda para a senhora e mais grave para o Caio.
func _voice(seed_n: int) -> PackedFloat32Array:
	var b := _buf(2.0)
	var vowels := [[750.0, 1200.0], [400.0, 2100.0], [320.0, 850.0], [520.0, 1750.0], [600.0, 1000.0]]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var ph := 0.0
	var syl_len := 1
	var syl_pos := 1
	var gap := false
	var f1 := 500.0
	var f2 := 1500.0
	var tf1 := f1
	var tf2 := f2
	var l1 := 0.0
	var b1 := 0.0
	var l2 := 0.0
	var b2 := 0.0
	for i in b.size():
		if syl_pos >= syl_len:  # nova sílaba (ou uma pausa curta entre palavras)
			syl_pos = 0
			gap = rng.randf() < 0.2
			syl_len = int(RATE * (rng.randf_range(0.07, 0.16) if gap else rng.randf_range(0.09, 0.19)))
			var v: Array = vowels[rng.randi() % vowels.size()]
			tf1 = v[0]
			tf2 = v[1]
		var t := float(syl_pos) / syl_len
		syl_pos += 1
		f1 = lerpf(f1, tf1, 0.003)  # desliza entre vogais (soa mais "falado")
		f2 = lerpf(f2, tf2, 0.003)
		var env := 0.0 if gap else pow(sin(PI * t), 0.6)
		var gt := float(i) / b.size()
		var f0 := 135.0 * (1.0 + 0.06 * sin(gt * 11.0)) * (1.12 - 0.25 * gt)  # entonação caindo
		ph += f0 / RATE
		if ph >= 1.0:
			ph -= 1.0
		var src := (1.0 - 2.0 * ph) * 0.6 + rng.randf_range(-0.12, 0.12)
		# Dois filtros de estado variável em paralelo (formantes F1 e F2).
		var k1 := 2.0 * sin(PI * f1 / RATE)
		l1 += k1 * b1
		b1 += k1 * (src - l1 - b1 / 5.0)
		var k2 := 2.0 * sin(PI * f2 / RATE)
		l2 += k2 * b2
		b2 += k2 * (src - l2 - b2 / 7.0)
		b[i] = (b1 + b2 * 0.5) * env
	# Normaliza e abafa um pouco (fala ouvida pela janela do carro).
	var peak := 0.001
	for x in b:
		peak = maxf(peak, absf(x))
	for i in b.size():
		var edge := minf(1.0, minf(i, b.size() - i) / (RATE * 0.05))
		b[i] = b[i] / peak * 0.55 * edge
	return _lowpass(b, 0.45)


## Pneu estourando: estalo seco e grave + chiado de ar vazando que vai morrendo,
## com o "flap-flap" da borracha batendo no asfalto por baixo.
func _tire_burst() -> PackedFloat32Array:
	var b := _buf(2.2)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := randf_range(-1.0, 1.0)
		lp += 0.25 * (n - lp)
		var bang := (lp * 1.6 + sin(TAU * 55.0 * t) * 0.8) * exp(-t * 22.0)
		var hiss := (n - lp) * 0.35 * exp(-t * 1.6) * minf(t * 30.0, 1.0)
		var flap := sin(TAU * 9.0 * t)
		var thump := lp * 0.5 * (1.0 if flap > 0.8 else 0.0) * exp(-t * 0.8)
		b[i] = clampf(bang + hiss + thump, -1.0, 1.0)
	return b


## Passo em terra batida: só ruído, sem nada tonal (a versão com senoide soava "eletrônica").
##   calcanhar → ruído grave abafado (peso do corpo) + "crec" de terra/pedrinha
##   ponta     → um "crec" menor, 60-110 ms depois
## O "crec" é ruído com grãos muito densos (centenas por segundo) e envelope de
## ~80 ms, passando por um passa-banda largo. Cada variação muda tempos e timbre.
func _footstep(heavy: bool, seed_n: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var b := _buf(0.3)
	var crunch := _buf(0.3)
	var low := _buf(0.3)
	var toe_t := rng.randf_range(0.05, 0.07) if heavy else rng.randf_range(0.075, 0.11)
	for hit in [[0.0, 1.0], [toe_t, 0.6]]:
		var i0 := int(float(hit[0]) * RATE)
		var amp: float = hit[1]
		var decay := rng.randf_range(35.0, 50.0) if heavy else rng.randf_range(45.0, 65.0)
		var grain := 0.0
		for i in range(i0, b.size()):
			var t := float(i - i0) / RATE
			var env := minf(t / 0.004, 1.0) * exp(-t * decay)
			if env < 0.001 and t > 0.01:
				break
			# Grãos: a cada amostra, chance de começar um estalinho novo.
			if rng.randf() < 0.012:
				grain = rng.randf_range(0.3, 1.0)
			grain *= 0.9
			crunch[i] += rng.randf_range(-1.0, 1.0) * (0.35 + grain) * env * amp
			low[i] += rng.randf_range(-1.0, 1.0) * env * amp * (1.0 if hit[0] == 0.0 else 0.4)
	crunch = _bandpass(crunch, rng.randf_range(1000.0, 1400.0), rng.randf_range(800.0, 1000.0), 0.9)
	low = _lowpass(_lowpass(low, 0.03), 0.05)  # "tum" abafado do peso
	for i in b.size():
		b[i] = crunch[i] * 0.9 + low[i] * (6.0 if heavy else 4.5)
	var peak := 0.001
	for x in b:
		peak = maxf(peak, absf(x))
	for i in b.size():
		b[i] = b[i] / peak * (0.75 if heavy else 0.6)
	return _lowpass(b, 0.3)  # tira o chiado agudo (centro do espectro ~1,5 kHz)


# --- troca do pneu ------------------------------------------------------------------------------

## Uma "batida" metálica curta: dois parciais agudos que somem rápido. Base dos sons da troca.
func _tick(b: PackedFloat32Array, at: float, f: float, amp: float, decay := 90.0) -> PackedFloat32Array:
	var i0 := int(at * RATE)
	for j in int(0.08 * RATE):
		if i0 + j >= b.size():
			break
		var t := float(j) / RATE
		var e := exp(-t * decay)
		b[i0 + j] += (sin(t * TAU * f) + sin(t * TAU * f * 1.53) * 0.5 + randf_range(-1, 1) * 0.4 * exp(-t * 400.0)) * e * amp
	return b  # (arrays empacotados podem ser cópia: quem chama reatribui)


## Chave de roda girando a porca: estalos de catraca em ritmo de mão (meia volta,
## pausa, meia volta) e não um tique-taque contínuo. `tight` = apertando, termina num tranco.
func _ratchet(tight: bool) -> PackedFloat32Array:
	var b := _buf(1.0)
	var t := 0.02
	for stroke in 2:
		for k in 6:
			b = _tick(b, t, randf_range(2600.0, 3000.0), 0.35)
			t += randf_range(0.045, 0.06)
		t += 0.16  # mão volta a chave
	# Rangido grave da rosca, embaixo dos estalos.
	var lp := 0.0
	for i in int(0.85 * RATE):
		var tt := float(i) / RATE
		lp += 0.05 * (randf_range(-1, 1) - lp)
		b[i] += lp * 1.2 * sin(clampf(tt / 0.85, 0, 1) * PI)
	if tight:
		b = _tick(b, 0.86, 900.0, 0.7, 30.0)
	return b


## Bombada do macaco hidráulico: alavanca rangendo e o "tum" do pistão subindo.
func _jack_pump() -> PackedFloat32Array:
	var b := _buf(0.7)
	for i in b.size():
		var t := float(i) / RATE
		var squeak := sin(t * TAU * (520.0 + 140.0 * sin(t * 9.0))) * 0.18 * sin(clampf(t / 0.35, 0, 1) * PI)
		var clunk := 0.0
		if t > 0.38:
			var u := t - 0.38
			clunk = (sin(u * TAU * 140.0) * 0.6 + randf_range(-1, 1) * 0.3 * exp(-u * 60.0)) * exp(-u * 18.0)
		b[i] = squeak + clunk
	return b


## Válvula do macaco aberta: chiado de óleo e o carro assentando.
func _jack_release() -> PackedFloat32Array:
	var b := _buf(1.6)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := randf_range(-1, 1)
		lp += 0.3 * (n - lp)
		b[i] = (n - lp) * 0.25 * minf(t * 10.0, 1.0) * exp(-t * 1.5)
		if t > 1.2:
			var u := t - 1.2
			b[i] += sin(u * TAU * 70.0) * exp(-u * 12.0) * 0.6
	return b


## Porca caindo na palma/encostando no metal.
func _nut_tink() -> PackedFloat32Array:
	var b := _buf(0.3)
	b = _tick(b, 0.0, 3400.0, 0.5, 40.0)
	b = _tick(b, 0.07, 3600.0, 0.2, 60.0)
	return b


## Mau contato de lâmpada: dois ou três estalinhos elétricos com um zumbido curtinho.
func _bulb_flicker() -> PackedFloat32Array:
	var b := _buf(0.45)
	for k in 3:
		var t0 := k * 0.12 + randf_range(0.0, 0.03)
		for i in range(int(t0 * RATE), mini(int((t0 + 0.07) * RATE), b.size())):
			var t := float(i) / RATE - t0
			var buzz := signf(sin(t * TAU * 120.0)) * 0.25 + randf_range(-1, 1) * 0.5 * exp(-t * 120.0)
			b[i] += buzz * exp(-t * 35.0) * (0.7 - k * 0.15)
	return _lowpass(b, 0.4)


## Choque elétrico: estalo + zumbido de 60 Hz rasgado.
func _zap() -> PackedFloat32Array:
	var b := _buf(0.8)
	for i in b.size():
		var t := float(i) / RATE
		var buzz := signf(sin(t * TAU * 60.0)) * 0.5 + sin(t * TAU * 120.0) * 0.3
		var crackle := randf_range(-1, 1) if randf() < 0.25 else 0.0
		b[i] = tanh((buzz + crackle) * 2.0 * exp(-t * 3.5)) * 0.9 + randf_range(-1, 1) * exp(-t * 60.0)
	return b


## Alavanca do quadro de luz: clack metálico seco + baque.
func _breaker() -> PackedFloat32Array:
	var b := _buf(0.5)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = randf_range(-1, 1) * exp(-t * 90.0) + sin(t * TAU * 1900.0) * exp(-t * 40.0) * 0.4 \
			+ sin(t * TAU * (90.0 - t * 60.0)) * exp(-t * 12.0) * 0.6
	return b
