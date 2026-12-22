extends Node
## Sons sintetizados por código (nenhum arquivo de áudio). Autoload "Sfx".
## Cada som é gerado uma vez em _ready como AudioStreamWAV de 16 bits mono.
## Qualidade "lo-fi" de propósito: 22 kHz, ruído e ondas simples.

const RATE := 22050

## Tocou um som pontual (as legendas de sons escutam). Sem posição: pos = Vector3.INF.
signal played(snd: String, pos: Vector3, max_dist: float)

var streams := {}
## Nó do mundo 3D onde os sons posicionais são criados (definido pelo main.gd).
var world_root: Node3D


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
	# Passos: 4 variações de cada (tocar sempre o mesmo som soa artificial). Ver pick().
	for i in 4:
		streams["passo_%d" % i] = _make(_footstep(false, 100 + i))
		streams["passo_forte_%d" % i] = _make(_footstep(true, 200 + i))
	streams["passo"] = streams["passo_0"]
	streams["passo_forte"] = streams["passo_forte_0"]
	streams["vidro"] = _make(_glass())
	streams["tiro"] = _make(_gunshot())
	streams["clique"] = _make(_click())
	streams["pegar"] = _make(_pickup())
	streams["gemido"] = _make(_groan())
	streams["susto"] = _make(_stinger())
	streams["jumpscare"] = _make(_jumpscare())
	streams["coracao"] = _make(_heartbeat(), true)
	streams["vento"] = _make(_loopify(_wind()), true)
	streams["drone"] = _make(_loopify(_drone()), true)
	streams["exaustor"] = _make(_loopify(_fan_hum()), true)
	streams["metal"] = _make(_metal())
	streams["madeira"] = _make(_wood_break())
	streams["baque"] = _make(_thud())
	streams["respiro"] = _make(_breath())
	streams["motor"] = _make(_engine())
	# Trilhas e ambiências (loops). Seed fixa: a música é sempre a mesma.
	seed(1998)
	streams["musica"] = _make(_music_suspense(), true)
	streams["musica_menu"] = _make(_music_menu(), true)
	streams["perseguicao"] = _make(_chase_music(), true)
	streams["tensao"] = _make(_loopify(_tension_music()), true)
	# Rodada 14: o grito agora é o áudio que o Nick mandou (assets/audio/grito_*.wav),
	# saturado até o teto e com um "improviso" no fim (o meio do grito volta mais grave,
	# tremendo, e sobe de novo para o tom do começo) para emendar quando ele repete.
	# As 3 variações são o mesmo grito em tons levemente diferentes.
	for k in SCREAMS:
		streams["visto_%d" % k] = load("res://assets/audio/grito_%d.wav" % k)
	streams["golpe"] = _make(_hit_impact())
	streams["amb_externo"] = _make(_loopify(_amb_exterior()), true)
	streams["amb_interno"] = _make(_loopify(_amb_interior()), true)
	streams["amb_cativeiro"] = _make(_loopify(_amb_captivity()), true)
	streams["motor_loop"] = _make(_engine_loop(), true)
	streams["vidro_quebra"] = _make(_glass_smash())
	streams["pneu"] = _make(_tire_burst())
	streams["catraca"] = _make(_ratchet(false))
	streams["catraca_aperta"] = _make(_ratchet(true))
	streams["macaco"] = _make(_jack_pump())
	streams["macaco_desce"] = _make(_jack_release())
	streams["porca"] = _make(_nut_tink())
	streams["arbusto"] = _make(_bush_rustle())
	streams["lampada"] = _make(_bulb_flicker())
	# Rodada 14: latido de verdade (gravação de pastor-alemão do dataset Barkopedia, licença
	# MIT: huggingface.co/datasets/ArlingtonCL2/Barkopedia_DOG_BREED_CLASSIFICATION_DATASET,
	# arquivos bark_13358 e bark_13157), 12% mais grave, saturado e com eco de sala escura.
	streams["latido"] = load("res://assets/audio/latido.wav")
	streams["ganido"] = load("res://assets/audio/ganido.wav")  # tiro no cachorro (gravação real, Barkopedia MIT)
	streams["gemido"] = load("res://assets/audio/gemido.wav")  # deitado, chorando
	# Rodada 17: caixinha de música do quarto do bebê (melodia original, gerada offline:
	# desafinada, "perdendo corda" até parar; ~1 min, toca uma vez).
	streams["caixinha"] = load("res://assets/audio/caixinha.wav")
	# Rodada 19: badalada grave do relógio de pêndulo (sino sintetizado offline, parciais
	# inarmônicos de gongo).
	streams["badalo"] = load("res://assets/audio/badalo.wav")
	streams["choque"] = _make(_zap())
	streams["mastigar"] = _make(_chew())
	streams["disjuntor"] = _make(_breaker())
	_make_events()
	for i in 3:
		streams["voz%d" % i] = _make(_voice(40 + i))
	randomize()
	print("Sfx: sons gerados em %d ms" % (Time.get_ticks_msec() - t))


## Sorteia uma das variações de um som ("passo" → "passo_0".."passo_3").
func pick(base: String) -> String:
	var n := "%s_%d" % [base, randi() % 4]
	return n if streams.has(n) else base


## Toca um som "na cabeça" do jogador (sem posição).
const SCREAMS := 3  ## variações do grito "ele te viu"

## Rodada 13: o grito já batia no teto digital, então "mais alto" de verdade só abaixando
## o RESTO. Tudo toca no bus "Mundo" (-6 dB); grito e latido no bus "Grito" (compressor
## que adensa sem mudar o som, 0 dB). Os dois vão para o Master (limitador).
const LOUD := ["visto_0", "visto_1", "visto_2", "latido"]


func _make_buses() -> void:
	if AudioServer.get_bus_index("Mundo") != -1:
		return
	for nm in ["Mundo", "Grito"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, nm)
		AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Mundo"), -9.0)
	# Sem compressor no Grito: o arquivo já vem saturado no teto, e o compressor só
	# tirava volume dele (era por isso que parecia mais baixo). O resto desce 9 dB.


func bus_for(snd: String) -> StringName:
	return &"Grito" if snd in LOUD else &"Mundo"


func play(snd: String, volume_db := 0.0, pitch_var := 0.08) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[snd]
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


## Toca um som no espaço 3D (precisa do world_root).
func play_at(snd: String, pos: Vector3, volume_db := 0.0, max_dist := 40.0, unit := 4.0) -> void:
	if Game.restoring:
		return
	if world_root == null:
		play(snd, volume_db)
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[snd]
	p.bus = bus_for(snd)
	p.volume_db = volume_db
	p.max_distance = max_dist
	p.unit_size = unit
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


func _glass() -> PackedFloat32Array:
	var b := _buf(0.5)
	for i in b.size():
		var t := float(i) / RATE
		var crackle := 1.0 if randf() < 0.04 * exp(-t * 6.0) else 0.0
		b[i] = (randf_range(-1, 1) * exp(-t * 18.0) * 0.5 + crackle * randf_range(-1, 1)) \
			+ sin(t * TAU * 3200.0) * exp(-t * 25.0) * 0.3
	return b


func _gunshot() -> PackedFloat32Array:
	var b := _buf(1.2)
	for i in b.size():
		var t := float(i) / RATE
		var crack := randf_range(-1, 1) * exp(-t * 30.0)
		var boom := sin(t * TAU * (70.0 - t * 30.0)) * exp(-t * 6.0)
		var tail := randf_range(-1, 1) * exp(-t * 4.0) * 0.25 # reverberação do sítio
		b[i] = crack + boom * 0.8 + tail
	return b


func _click() -> PackedFloat32Array:
	var b := _buf(0.06)
	for i in b.size():
		b[i] = randf_range(-1, 1) * exp(-float(i) / RATE * 120.0) * 0.6
	return b


func _pickup() -> PackedFloat32Array:
	var b := _buf(0.25)
	for i in b.size():
		var t := float(i) / RATE
		var f := 520.0 if t < 0.1 else 390.0
		b[i] = signf(sin(t * TAU * f)) * 0.15 * exp(-fmod(t, 0.1) * 20.0)
	return b


## Estertor seco: o ar raspando numa garganta morta. Sem tom nenhum (o gemido antigo,
## um "hooo" grave com vibrato, soava como coruja através das paredes). Ruído em dois
## formantes abafados, picotado por pulsos irregulares (~20-35 por segundo, tipo
## "vocal fry"), entrando e saindo como uma respiração arrastada.
func _groan() -> PackedFloat32Array:
	var dur := 2.4
	var n := int(dur * RATE)
	var noise := PackedFloat32Array()
	noise.resize(n)
	for i in n:
		noise[i] = randf_range(-1, 1)
	var f1 := _bandpass(noise, 420.0, 360.0, 3.0)
	var f2 := _bandpass(noise, 1100.0, 900.0, 4.0)
	var b := _buf(dur)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		# Duas "puxadas" de ar: uma longa e um engasgo curto no fim.
		var env := sin(PI * clampf(t / 1.6, 0.0, 1.0)) + 0.6 * sin(PI * clampf((t - 1.7) / 0.6, 0.0, 1.0))
		ph += (22.0 + 12.0 * sin(t * 3.1) + randf_range(-6.0, 6.0)) / RATE
		var click := pow(1.0 - fmod(ph, 1.0), 6.0)  # pulsos estalados da garganta
		b[i] = (f1[i] * 1.2 + f2[i] * 0.6) * (0.25 + click * 1.4) * env
	for i in n:
		b[i] = tanh(b[i] * 1.6) * 0.8
	return _lowpass(b, 0.35)


func _stinger() -> PackedFloat32Array:
	# Acorde dissonante agudo + batida grave: toca quando ele te vê.
	var b := _buf(1.8)
	for i in b.size():
		var t := float(i) / RATE
		var env := exp(-t * 1.8)
		var s := sin(t * TAU * 440.0) + sin(t * TAU * 466.2) + sin(t * TAU * 622.0) * 0.6
		var hit := sin(t * TAU * 50.0) * exp(-t * 8.0)
		b[i] = (s * 0.18 + randf_range(-1, 1) * 0.15) * env + hit * 0.8
	return b


func _heartbeat() -> PackedFloat32Array:
	var b := _buf(0.8)
	for i in b.size():
		var t := float(i) / RATE
		var a := exp(-t * 25.0) * sin(t * TAU * 55.0)
		var t2 := maxf(t - 0.22, 0.0)
		var c := exp(-t2 * 25.0) * sin(t2 * TAU * 50.0) * (1.0 if t > 0.22 else 0.0)
		b[i] = (a + c * 0.7) * 0.9
	return b


func _wind() -> PackedFloat32Array:
	var b := _buf(6.0)
	var y := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var k := 0.01 + 0.015 * (0.5 + 0.5 * sin(t * TAU / 6.0)) # rajadas lentas (período = loop)
		y += k * (randf_range(-1, 1) - y)
		b[i] = y * 4.0
	return b


func _drone() -> PackedFloat32Array:
	var b := _buf(8.0)
	for i in b.size():
		var t := float(i) / RATE
		# Frequências múltiplas de 1/8 Hz para o loop fechar sem estalo.
		b[i] = (sin(t * TAU * 41.0) + sin(t * TAU * 41.625) * 0.8 + sin(t * TAU * 61.5) * 0.3) * 0.2
	return b


func _metal() -> PackedFloat32Array:
	var b := _buf(1.0)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = (sin(t * TAU * 830.0) + sin(t * TAU * 1210.0) * 0.6 + sin(t * TAU * 2300.0) * 0.3) \
			* exp(-t * 5.0) * 0.4 + randf_range(-1, 1) * exp(-t * 40.0)
	return b


func _wood_break() -> PackedFloat32Array:
	var b := _buf(0.7)
	for i in b.size():
		var t := float(i) / RATE
		var snaps := randf_range(-1, 1) if randf() < 0.3 * exp(-t * 5.0) else 0.0
		b[i] = randf_range(-1, 1) * exp(-t * 14.0) * 0.6 + snaps
	return _lowpass(b, 0.3)


func _thud() -> PackedFloat32Array:
	var b := _buf(0.9)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = sin(t * TAU * (60.0 - t * 40.0)) * exp(-t * 5.0) + randf_range(-1, 1) * exp(-t * 20.0) * 0.5
	return b


func _breath() -> PackedFloat32Array:
	var b := _buf(1.1)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = randf_range(-1, 1) * pow(sin(clampf(t / 1.1, 0, 1) * PI), 2.0) * 0.5
	return _lowpass(b, 0.15)


func _engine() -> PackedFloat32Array:
	var b := _buf(3.0)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var f := 25.0 + 30.0 * minf(t, 1.5)
		phase += f / RATE
		b[i] = (signf(sin(phase * TAU)) * 0.4 + randf_range(-1, 1) * 0.3) * minf(t * 3.0, 1.0)
	return _lowpass(b, 0.1)


# --- música e ambiência --------------------------------------------------------------
# Tudo em loop: a duração de cada trecho fecha exatamente no fim do buffer, e os
# envelopes voltam a zero na emenda, para o loop não estalar.

func _note_hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## Música de suspense: pad grave em Lá menor (Am → F → Dm → E) e notas soltas
## de "piano" (seno com decaimento) aparecendo devagar, sem ritmo marcado.
func _music_suspense() -> PackedFloat32Array:
	# 8 acordes x 6 s = loop de 48 s (com 24 s a repetição ficava fácil de notar).
	var seg := 6.0
	var chords := [[45, 52, 57, 60], [41, 48, 53, 57], [38, 45, 50, 53], [40, 47, 52, 56],
		[45, 52, 55, 60], [43, 50, 55, 58], [41, 48, 53, 60], [40, 47, 52, 59]]
	var b := _buf(seg * chords.size())
	var hz := []
	for c in chords:
		var row := []
		for n in c:
			row.append(_note_hz(n))
		hz.append(row)
	for i in b.size():
		var t := float(i) / RATE
		var ci := int(t / seg)
		var lt := fmod(t, seg)
		var env := minf(lt / 1.5, 1.0) * minf((seg - lt) / 1.5, 1.0)  # entra e sai devagar
		var v := 0.0
		for f in hz[ci]:
			# Sem a cópia desafinada: o batimento entre as duas fazia um "uá-uá" pulsando
			# (parecia motor ou asa batendo). No lugar, a oitava de cima bem baixinha.
			v += sin(t * TAU * f) + 0.12 * sin(t * TAU * f * 2.0)
		b[i] = v * env * 0.045
	# Notas de piano: escala de Lá menor, oitava 4-5, em tempos sorteados.
	var scale := [69, 71, 72, 74, 76, 77, 79, 81]
	var tpos := 1.0
	while tpos < b.size() / float(RATE) - 3.0:
		var f := _note_hz(scale[randi() % scale.size()] - (12 if randf() < 0.4 else 0))
		var start := int(tpos * RATE)
		for k in int(2.8 * RATE):
			var tt := float(k) / RATE
			b[start + k] += (sin(tt * TAU * f) + 0.35 * sin(tt * TAU * f * 2.0)) * exp(-tt * 1.8) * 0.09 * minf(tt * 200.0, 1.0)
		tpos += randf_range(1.2, 3.2)
	return b


## Tema do menu: mesma ideia, mais lento e com uma caixinha de música desafinada.
func _music_menu() -> PackedFloat32Array:
	var dur := 16.0
	var b := _buf(dur)
	var melody := [76, 72, 69, 71, 72, 69, 68, 64]  # cai e termina em sol# (tensão)
	for i in b.size():
		var t := float(i) / RATE
		var env := minf(t / 2.0, 1.0) * minf((dur - t) / 2.0, 1.0)
		b[i] = (sin(t * TAU * _note_hz(33)) + 0.6 * sin(t * TAU * _note_hz(40)) + 0.25 * sin(t * TAU * _note_hz(39.9))) * env * 0.06
	for n in melody.size():
		var start := int((0.5 + n * 1.9) * RATE)
		var f := _note_hz(melody[n] + 0.25 * sin(n))  # desafinada de propósito
		for k in int(2.5 * RATE):
			if start + k >= b.size():
				break
			var tt := float(k) / RATE
			b[start + k] += (sin(tt * TAU * f) + 0.5 * sin(tt * TAU * f * 3.01)) * exp(-tt * 2.5) * 0.08
	return b


## Perseguição: pulso grave rápido + cluster dissonante agudo. Fica mudo até ele te caçar.
func _chase_music() -> PackedFloat32Array:
	var dur := 4.0
	var b := _buf(dur)
	var beat := 60.0 / 150.0
	for i in b.size():
		var t := float(i) / RATE
		var bt := fmod(t, beat / 2.0)
		var pulse := sin(t * TAU * 55.0) * exp(-bt * 18.0)
		var accent := (sin(t * TAU * 41.2) * exp(-fmod(t, beat * 2.0) * 6.0)) * 0.8
		var cluster := (sin(t * TAU * 880.0) + sin(t * TAU * 932.3) + sin(t * TAU * 987.8)) * 0.04 * (0.5 + 0.5 * sin(t * TAU * 0.5))
		b[i] = (pulse + accent) * 0.35 + cluster
	return b



## Tensão média (depois que ele te perde de vista, enquanto ainda procura): sem
## pulso nem batimento (o Nick não gosta de "uá-uá"). Um Lá grave parado, um trítono
## de cordas (ruído filtrado com arco lento) e um "violino" agudo que desliza devagar
## entre notas dissonantes. 24 s, fechado pelo _loopify.
func _tension_music() -> PackedFloat32Array:
	var dur := 24.5
	var b := _buf(dur)
	var bow := _buf(dur)
	for i in bow.size():
		bow[i] = randf_range(-1, 1)
	bow = _bandpass(bow, 311.0, 311.0, 18.0)  # Ré# : trítono contra o Lá
	var glide := [88, 87, 89, 86, 88]          # notas do agudo (MIDI), 4,9 s cada
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var low := sin(t * TAU * 55.0) * 0.5 + sin(t * TAU * 82.4) * 0.18
		var swell := 0.55 + 0.45 * sin(TAU * t / 12.25 - 1.2)  # cresce e recua devagar
		var seg := t / 4.9
		var a := int(seg) % glide.size()
		var nb := (a + 1) % glide.size()
		var fr := smoothstep(0.6, 1.0, fmod(seg, 1.0))        # desliza no fim de cada trecho
		var f := _note_hz(lerpf(glide[a], glide[nb], fr))
		ph += f / RATE
		var hi := (sin(ph * TAU) + 0.3 * sin(ph * TAU * 2.0)) * 0.035
		b[i] = low * 0.16 + bow[i] * 0.3 * swell + hi * (0.4 + 0.6 * swell)
	return b


## "Ele te viu": GRITO (3 variações). A versão de metais/cordas soava "zoada" e o grito
## com tremido de volume parecia risada. Aqui é uma voz contínua, sem pulsar:
##   fonte  = serra (cordas vocais) com o tom tremendo aleatório + sub-harmônico (meia
##            frequência: dá a rouquidão de garganta rasgada) + ar (ruído)
##   vogal  = 3-4 formantes fixos (filtros passa-faixa) → "AAAH", "ÉÉÉ", "IIIH"
##   2ª voz = mesma coisa um pouco desafinada, mais baixa (soa inumano, duas gargantas)
##   tudo saturado (tanh), com uma pancada grave curta no começo para o susto.
##   0: guincho que sobe e segura   1: uivo que desce   2: engasgo e grito estrangulado
func _scream(variant: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7700 + variant
	var dur: float = [1.9, 2.2, 1.7][variant]
	var n := int(dur * RATE)
	var formants: Array = [[950.0, 1450.0, 2700.0, 3600.0], [700.0, 1900.0, 2800.0, 3500.0], [480.0, 2250.0, 3050.0, 3700.0]][variant]
	var gains := [1.0, 0.8, 0.55, 0.35]
	var voices := []
	for v in 2:
		var src := PackedFloat32Array()
		src.resize(n)
		var ph := rng.randf()
		var sub_ph := 0.0
		var jit := 0.0
		var det: float = 1.0 if v == 0 else [1.059, 0.94, 1.12][variant]
		for i in n:
			var t := float(i) / RATE
			var f0: float
			match variant:
				0: f0 = lerpf(520.0, 880.0, minf(t / 0.35, 1.0)) - maxf(t - (dur - 0.35), 0.0) * 800.0
				1: f0 = lerpf(780.0, 420.0, pow(t / dur, 0.8))
				_: f0 = 0.0 if t < 0.16 else lerpf(600.0, 960.0, minf((t - 0.16) / 0.25, 1.0))
			jit += 0.003 * (rng.randf_range(-1, 1) - jit)
			f0 *= det * (1.0 + jit * 4.0 + 0.012 * sin(t * TAU * 6.3))
			ph += f0 / RATE
			sub_ph += f0 * 0.5 / RATE
			var saw := fmod(ph, 1.0) * 2.0 - 1.0
			var sub := (1.0 if fmod(sub_ph, 1.0) < 0.5 else -1.0) * (0.45 if variant == 2 else 0.3)
			var air := rng.randf_range(-1, 1) * (0.6 if f0 == 0.0 else 0.3)  # no engasgo, só ar
			src[i] = (saw + sub if f0 > 0.0 else 0.0) + air
		var mix := PackedFloat32Array()
		mix.resize(n)
		for fi in formants.size():
			var band := _bandpass(src, formants[fi] * (1.0 if v == 0 else 1.04), formants[fi] * (1.0 if v == 0 else 1.04), 6.0 + fi * 2.0)
			for i in n:
				mix[i] += band[i] * gains[fi]
		voices.append(mix)
	# Normaliza antes de saturar: os filtros ressonantes amplificam muito, e saturar
	# demais vira um chiado quadrado (perde a "voz").
	var peak := 0.001
	for i in n:
		peak = maxf(peak, absf(voices[0][i] * 1.6 + voices[1][i] * 0.9))
	var b := _buf(dur)
	for i in n:
		var t := float(i) / RATE
		var env := minf(t / 0.03, 1.0) * minf((dur - t) / 0.3, 1.0)
		var boom := sin(TAU * (48.0 * t - 30.0 * t * t)) * exp(-t * 9.0) * 1.2
		# Drive alto: o grito já batia no volume máximo da placa, então "mais alto" só dá
		# deixando ele mais denso (mais energia média) — e abaixando o resto (main.gd).
		b[i] = tanh((voices[0][i] * 1.6 + voices[1][i] * 0.9) / peak * env * 4.0 + boom) * 0.98
	return b


## Pancada do golpe (quando ele te acerta mas não derruba).
func _hit_impact() -> PackedFloat32Array:
	var b := _buf(0.7)
	for i in b.size():
		var t := float(i) / RATE
		var body := sin(TAU * (90.0 * t - 40.0 * t * t)) * exp(-t * 9.0)
		var crack := randf_range(-1, 1) * exp(-t * 45.0)
		b[i] = tanh((body * 1.4 + crack) * 2.0) * 0.85
	return _lowpass(b, 0.4)


## Externo (loop de 24 s): vento com rajadas + um coro de grilos BEM baixo e distante,
## cada grilo com ritmo, tom e "fôlego" próprios (somem e voltam ao longo do loop).
## Os sons marcantes (grilo perto, sapo, coruja, cachorro, galho) são eventos soltos
## tocados em posições e intervalos aleatórios pelo main (ver EVENTOS_EXTERNOS).
func _amb_exterior() -> PackedFloat32Array:
	# Sem bipes: pulsos curtos e irregulares soavam como estalos de contador Geiger
	# (pior ainda abafados pelo vidro do carro). O "coro" de insetos é um chiado agudo
	# filtrado com modulação senoidal lenta e suave; os grilos de verdade são eventos.
	var dur := 24.0
	var b := _buf(dur)
	var bed := _buf(dur)
	var y := 0.0
	for i in b.size():
		var t := float(i) / RATE
		y += 0.004 * (randf_range(-1, 1) - y)
		var gust := 0.55 + 0.3 * sin(TAU * t * 2.0 / dur) + 0.15 * sin(TAU * t * 5.0 / dur + 1.0)
		b[i] = y * 1.4 * gust
		bed[i] = randf_range(-1, 1)
	bed = _bandpass(bed, 4300.0, 4300.0, 6.0)
	for i in b.size():
		var t := float(i) / RATE
		# Sem trinado (o seno de 38 Hz soava como inseto voando em volta). Só um chiado
		# bem baixo que cresce e diminui devagar.
		var swell := 0.6 + 0.4 * sin(TAU * t * 3.0 / dur)
		b[i] += bed[i] * 0.006 * swell
	return b


## Eventos soltos do ambiente externo. Cada um é tocado com volume, tom e posição
## sorteados, então a noite nunca repete do mesmo jeito.
const EVENTOS_EXTERNOS := ["ev_grilo_0", "ev_grilo_1", "ev_grilo_2", "ev_sapo", "ev_sapo_1",
	"ev_coruja", "ev_cachorro", "ev_galho", "ev_curiango"]
const EVENTOS_INTERNOS := ["ev_rangido_0", "ev_rangido_1", "ev_estalo", "ev_baque_longe"]


func _make_events() -> void:
	for i in 3:
		streams["ev_grilo_%d" % i] = _make(_ev_cricket(300 + i))
	streams["ev_sapo"] = _make(_ev_frog(41))
	streams["ev_sapo_1"] = _make(_ev_frog(42))
	streams["ev_coruja"] = _make(_ev_owl())
	streams["ev_cachorro"] = _make(_ev_dog())
	streams["ev_galho"] = _make(_ev_twig())
	streams["ev_curiango"] = _make(_ev_nightjar())
	for i in 2:
		streams["ev_rangido_%d" % i] = _make(_ev_creak(70 + i))
	streams["ev_estalo"] = _make(_ev_twig())
	streams["ev_baque_longe"] = _make(_lowpass(_thud(), 0.2))


func _ev_cricket(seed_n: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var dur := rng.randf_range(1.8, 3.2)
	var b := _buf(dur)
	var f := rng.randf_range(3800.0, 4900.0)
	var period := rng.randf_range(0.25, 0.5)
	var pulses := rng.randi_range(2, 5)
	for i in b.size():
		var t := float(i) / RATE
		var lt := fmod(t, period)
		if lt < 0.03 * pulses:
			var e := pow(sin(PI * fmod(lt, 0.03) / 0.03), 2.0)
			b[i] = sin(TAU * f * t) * e * 0.25 * minf(1.0, (dur - t) * 3.0)
	return b


func _ev_frog(seed_n: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var n := rng.randi_range(2, 4)
	var b := _buf(0.45 * n + 0.3)
	var base := rng.randf_range(150.0, 230.0)
	for k in n:
		var t0 := k * rng.randf_range(0.38, 0.5)
		for i in range(int(t0 * RATE), mini(int((t0 + 0.28) * RATE), b.size())):
			var t := float(i) / RATE - t0
			var f := base + 50.0 * sin(t * TAU * 28.0)
			b[i] += signf(sin(TAU * f * t)) * 0.18 * exp(-t * 8.0) * minf(t * 60.0, 1.0)
	return _lowpass(b, 0.25)


func _ev_owl() -> PackedFloat32Array:
	# "Hu... hu-hu": senoides graves com ataque suave e um pouco de sopro.
	var b := _buf(2.4)
	for h in [[0.0, 0.5, 380.0], [0.9, 0.25, 360.0], [1.25, 0.55, 330.0]]:
		var t0: float = h[0]
		var ln: float = h[1]
		for i in range(int(t0 * RATE), mini(int((t0 + ln) * RATE), b.size())):
			var t := float(i) / RATE - t0
			var e := sin(PI * t / ln)
			b[i] += (sin(TAU * h[2] * t) + randf_range(-0.15, 0.15)) * e * 0.35
	return _lowpass(b, 0.3)


func _ev_dog() -> PackedFloat32Array:
	# Cachorro latindo longe: serra curta passando por formante, bem abafada.
	var b := _buf(1.8)
	for t0: float in [0.0, 0.35, 1.1]:
		for i in range(int(t0 * RATE), mini(int((t0 + 0.18) * RATE), b.size())):
			var t := float(i) / RATE - t0
			var f := 420.0 - t * 600.0
			b[i] += (fmod(f * t, 1.0) * 2.0 - 1.0) * exp(-t * 14.0) * 0.5
	b = _bandpass(b, 900.0, 800.0, 2.0)
	return _lowpass(b, 0.2)


func _ev_twig() -> PackedFloat32Array:
	var b := _buf(0.35)
	for k in 3:
		var t0 := k * 0.05 + randf_range(0.0, 0.02)
		for i in range(int(t0 * RATE), mini(int((t0 + 0.02) * RATE), b.size())):
			var t := float(i) / RATE - t0
			b[i] += randf_range(-1.0, 1.0) * exp(-t * 200.0) * (0.8 - k * 0.2)
	return _bandpass(b, 2200.0, 1500.0, 1.2)


func _ev_nightjar() -> PackedFloat32Array:
	# Curiango: assobio que desce de tom, duas vezes.
	var b := _buf(1.6)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var lt := fmod(t, 0.75)
		var e := sin(PI * lt / 0.45) if lt < 0.45 else 0.0
		var f := 2600.0 - lt * 1600.0
		ph += TAU * f / RATE
		b[i] = sin(ph) * e * 0.22
	return b


func _ev_creak(seed_n: int) -> PackedFloat32Array:
	# Rangido de madeira: "serra" com tom oscilando, fraca e abafada.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var dur := rng.randf_range(0.7, 1.4)
	var b := _buf(dur)
	var base := rng.randf_range(200.0, 340.0)
	var wob := rng.randf_range(5.0, 9.0)
	var ph := 0.0
	for i in b.size():
		var t := float(i) / RATE
		ph += (base + 90.0 * sin(t * wob)) / RATE
		var stick := 0.5 + 0.5 * sin(t * TAU * 21.0)
		b[i] = (fmod(ph, 1.0) * 2.0 - 1.0) * sin(PI * t / dur) * stick * 0.3
	return _lowpass(b, 0.3)


## Interno: zumbido de cômodo fechado (os rangidos são eventos soltos).
func _amb_interior() -> PackedFloat32Array:
	var dur := 12.0
	var b := _buf(dur)
	var y := 0.0
	for i in b.size():
		var t := float(i) / RATE
		y += 0.002 * (randf_range(-1, 1) - y)
		# Só o "som de cômodo fechado" (ar parado + zumbido elétrico). Rangidos e estalos
		# são eventos soltos (EVENTOS_INTERNOS), para não repetir no mesmo ponto do loop.
		b[i] = y * 2.5 + sin(t * TAU * 60.0) * 0.004  # zumbido elétrico quase inaudível
	return _lowpass(b, 0.35)


## Cativeiro: goteira (bipes que caem de tom) + zumbido elétrico da lâmpada.
func _amb_captivity() -> PackedFloat32Array:
	# Tom de sala fechada: ruído grave abafado que respira devagar (16 s, fecha sem emenda
	# pelo _loopify). Sem gotas nem zumbido: os pings repetidos a cada 6 s cansavam.
	var dur := 16.0
	var b := _buf(dur)
	var lp := 0.0
	var lp2 := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp += 0.02 * (randf_range(-1, 1) - lp)
		lp2 += 0.05 * (lp - lp2)
		b[i] = lp2 * 6.0 * (0.8 + 0.2 * sin(t * TAU / 8.0))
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


func _glass_smash() -> PackedFloat32Array:
	var b := _buf(1.2)
	for i in b.size():
		var t := float(i) / RATE
		var shards := randf_range(-1, 1) if randf() < 0.25 * exp(-t * 3.0) else 0.0
		b[i] = randf_range(-1, 1) * exp(-t * 12.0) + shards + sin(t * TAU * 60.0) * exp(-t * 10.0)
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


## Jumpscare: grito rasgado + guincho metálico + pancada grave, tudo distorcido.
##   0,00 s  pancada sub-grave e estalo
##   0,00 s  grito: ruído com dois formantes subindo (tipo "AAAH" desumano)
##   0,05 s  guincho: 3 serras desafinadas subindo de tom, com vibrato nervoso
##   cauda   distorção e eco curto, caindo até sumir em ~2,4 s
func _jumpscare() -> PackedFloat32Array:
	var dur := 2.4
	var n := int(dur * RATE)
	var noise := PackedFloat32Array()
	noise.resize(n)
	for i in n:
		noise[i] = randf_range(-1, 1)
	var f1 := _bandpass(noise, 650.0, 900.0, 6.0)    # formante 1 (garganta)
	var f2 := _bandpass(noise, 1500.0, 2300.0, 8.0)  # formante 2 (boca aberta)
	var b := _buf(dur)
	var ph := [0.0, 0.0, 0.0]
	var det := [1.0, 1.013, 0.987]
	for i in n:
		var t := float(i) / RATE
		var env := minf(t * 60.0, 1.0) * exp(-t * 2.0)
		var scream := (f1[i] * 1.4 + f2[i]) * env * 2.2
		var screech := 0.0
		if t > 0.05:
			var base := 700.0 + 900.0 * minf((t - 0.05) * 1.5, 1.0) + 40.0 * sin(t * TAU * 13.0)
			for k in 3:
				ph[k] += base * det[k] / RATE
				screech += fmod(ph[k], 1.0) * 2.0 - 1.0
			screech *= 0.3 * exp(-(t - 0.05) * 2.2)
		var boom := sin(t * TAU * (55.0 - 25.0 * t)) * exp(-t * 4.0) * 1.4
		var crack := randf_range(-1, 1) * exp(-t * 40.0)
		b[i] = scream + screech + boom + crack
	# Eco curto (sala apertada / cabine do carro), antes da distorção.
	var d := int(0.09 * RATE)
	for i in range(n - 1, d - 1, -1):
		b[i] += b[i - d] * 0.35
	# tanh = distorção: deixa o som "estourado", como gravado alto demais na fita,
	# mas sem virar um paredão constante (o envelope ainda cai).
	for i in n:
		b[i] = tanh(b[i] * 1.4) * 0.9
	return b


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


## Alguém mexendo no mato: chiado de folhas (ruído filtrado em ondas irregulares)
## com estalinhos de galho no meio.
func _bush_rustle() -> PackedFloat32Array:
	var b := _buf(1.4)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := randf_range(-1, 1)
		lp += 0.35 * (n - lp)
		var env := clampf(sin(t / 1.4 * PI), 0.0, 1.0) * (0.55 + 0.45 * sin(t * 11.0 + sin(t * 4.0) * 2.0))
		b[i] = (n - lp * 0.6) * env * 0.45
	b = _bandpass(b, 2500.0, 2200.0, 1.0)
	for k in 4:
		b = _tick(b, randf_range(0.15, 1.1), randf_range(1500.0, 2200.0), 0.25, 160.0)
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


## Cachorro latindo PERTO, bravo (refeito na rodada 13: o 1º parecia "serra"). Modelo de
## voz: pulsos de garganta (fonte rica em harmônicos) com o tom subindo e caindo rápido,
## passando por 3 formantes (ressonâncias da boca de cachorro, ~550/1250/2600 Hz), mais
## um sopro rouco no ataque. Padrão "au... au-au", e um rosnado curto no fim.
func _bark() -> PackedFloat32Array:
	var b := _buf(1.5)
	var pattern := [[0.0, 0.17, 1.0], [0.42, 0.15, 0.95], [0.64, 0.19, 1.0]]
	for bk in pattern:
		var t0: float = bk[0]
		var dur: float = bk[1]
		var amp: float = bk[2]
		var src := PackedFloat32Array()
		src.resize(int(dur * RATE))
		var ph := 0.0
		var f_base := randf_range(330.0, 380.0)
		for i in src.size():
			var t := float(i) / RATE
			var k := t / dur
			# Tom: sobe rápido no começo ("a"), cai no fim ("u").
			var f := f_base * (1.0 + 0.55 * sin(PI * minf(k * 1.6, 1.0)) - 0.35 * k)
			f *= 1.0 + randf_range(-0.03, 0.03)  # aspereza (jitter)
			ph += f / RATE
			var frac := fmod(ph, 1.0)
			# Pulso de garganta: subida curta, queda exponencial (bem rico em harmônicos).
			var pulse := exp(-frac * 7.0) - 0.15
			var noise := randf_range(-1.0, 1.0) * (0.55 if t < 0.03 else 0.18)
			var env := minf(t / 0.006, 1.0) * pow(1.0 - k, 0.6)
			src[i] = (pulse + noise) * env
		var out := PackedFloat32Array()
		out.resize(src.size())
		for fm in [[560.0, 140.0, 1.0], [1250.0, 220.0, 0.8], [2600.0, 350.0, 0.35]]:
			var r := exp(-PI * fm[1] / RATE)
			var a1 := 2.0 * r * cos(TAU * fm[0] / RATE)
			var a2 := -r * r
			var y1 := 0.0
			var y2 := 0.0
			for i in src.size():
				var y := (1.0 - r) * src[i] + a1 * y1 + a2 * y2
				y2 = y1
				y1 = y
				out[i] += y * fm[2]
		var s0 := int(t0 * RATE)
		for i in out.size():
			if s0 + i < b.size():
				b[s0 + i] += out[i] * amp
	# Rosnado curto e grave depois do último latido.
	var g0 := int(0.9 * RATE)
	var gph := 0.0
	for i in range(g0, b.size()):
		var t := float(i - g0) / RATE
		gph += (95.0 + randf_range(-8.0, 8.0)) / RATE
		var env := minf(t / 0.05, 1.0) * maxf(0.0, 1.0 - t / 0.55)
		b[i] += (exp(-fmod(gph, 1.0) * 5.0) - 0.2) * env * 0.25
	# Normaliza e satura de leve (alto, mas ainda soa como bicho).
	var peak := 0.0
	for v in b:
		peak = maxf(peak, absf(v))
	for i in b.size():
		b[i] = tanh(b[i] / maxf(peak, 0.0001) * 2.2) * 0.98
	return b


## Choque elétrico: estalo + zumbido de 60 Hz rasgado.
func _zap() -> PackedFloat32Array:
	var b := _buf(0.8)
	for i in b.size():
		var t := float(i) / RATE
		var buzz := signf(sin(t * TAU * 60.0)) * 0.5 + sin(t * TAU * 120.0) * 0.3
		var crackle := randf_range(-1, 1) if randf() < 0.25 else 0.0
		b[i] = tanh((buzz + crackle) * 2.0 * exp(-t * 3.5)) * 0.9 + randf_range(-1, 1) * exp(-t * 60.0)
	return b


## Mastigando carne (o cachorro, ou ele na sala de carnes): estalos molhados abafados.
func _chew() -> PackedFloat32Array:
	var b := _buf(1.6)
	for k in 5:
		var t0 := k * 0.3 + randf_range(0.0, 0.05)
		for i in range(int(t0 * RATE), mini(int((t0 + 0.16) * RATE), b.size())):
			var t := float(i) / RATE - t0
			b[i] += randf_range(-1, 1) * exp(-t * 30.0) * 0.8 + sin(t * TAU * 90.0) * exp(-t * 20.0) * 0.5
	return _lowpass(b, 0.25)


## Alavanca do quadro de luz: clack metálico seco + baque.
func _breaker() -> PackedFloat32Array:
	var b := _buf(0.5)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = randf_range(-1, 1) * exp(-t * 90.0) + sin(t * TAU * 1900.0) * exp(-t * 40.0) * 0.4 \
			+ sin(t * TAU * (90.0 - t * 60.0)) * exp(-t * 12.0) * 0.6
	return b
