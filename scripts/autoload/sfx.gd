extends Node
## Sons sintetizados por código (nenhum arquivo de áudio). Autoload "Sfx".
## Cada som é gerado uma vez em _ready como AudioStreamWAV de 16 bits mono.
## Qualidade "lo-fi" de propósito: 22 kHz, ruído e ondas simples.

const RATE := 22050

var streams := {}
## Nó do mundo 3D onde os sons posicionais são criados (definido pelo main.gd).
var world_root: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var t := Time.get_ticks_msec()
	streams["passo"] = _make(_step(0.09, 900.0))
	streams["passo_forte"] = _make(_step(0.12, 1400.0))
	streams["vidro"] = _make(_glass())
	streams["tiro"] = _make(_gunshot())
	streams["clique"] = _make(_click())
	streams["pegar"] = _make(_pickup())
	streams["gemido"] = _make(_groan())
	streams["susto"] = _make(_stinger())
	streams["jumpscare"] = _make(_jumpscare())
	streams["coracao"] = _make(_heartbeat(), true)
	streams["vento"] = _make(_wind(), true)
	streams["drone"] = _make(_drone(), true)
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
	streams["amb_externo"] = _make(_amb_exterior(), true)
	streams["amb_interno"] = _make(_amb_interior(), true)
	streams["amb_cativeiro"] = _make(_amb_captivity(), true)
	streams["motor_loop"] = _make(_engine_loop(), true)
	streams["vidro_quebra"] = _make(_glass_smash())
	streams["pneu"] = _make(_tire_burst())
	for i in 3:
		streams["voz%d" % i] = _make(_voice(40 + i))
	randomize()
	print("Sfx: sons gerados em %d ms" % (Time.get_ticks_msec() - t))


## Toca um som "na cabeça" do jogador (sem posição).
func play(snd: String, volume_db := 0.0, pitch_var := 0.08) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[snd]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p


## Toca um som no espaço 3D (precisa do world_root).
func play_at(snd: String, pos: Vector3, volume_db := 0.0, max_dist := 40.0) -> void:
	if world_root == null:
		play(snd, volume_db)
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[snd]
	p.volume_db = volume_db
	p.max_distance = max_dist
	p.unit_size = 4.0
	p.pitch_scale = 1.0 + randf_range(-0.08, 0.08)
	world_root.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


func loop(snd: String, volume_db := 0.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = streams[snd]
	p.volume_db = volume_db
	add_child(p)
	p.play()
	return p


# --- síntese -------------------------------------------------------------------

func _make(samples: PackedFloat32Array, looped := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w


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


func _step(dur: float, bright: float) -> PackedFloat32Array:
	var b := _buf(dur)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = randf_range(-1, 1) * exp(-t * 45.0)
	return _lowpass(b, bright / RATE * 6.0)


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


func _groan() -> PackedFloat32Array:
	# Gemido seco: dente de serra grave com vibrato irregular + chiado, bem abafado.
	var b := _buf(2.2)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var f := 62.0 + 10.0 * sin(t * 5.3) + 6.0 * sin(t * 13.0) - t * 8.0
		phase += f / RATE
		var saw := fmod(phase, 1.0) * 2.0 - 1.0
		var env := sin(clampf(t / 2.2, 0, 1) * PI)
		b[i] = (saw * 0.7 + randf_range(-1, 1) * 0.35) * env
	return _lowpass(b, 0.08)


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
	var seg := 6.0
	var chords := [[45, 52, 57, 60], [41, 48, 53, 57], [38, 45, 50, 53], [40, 47, 52, 56]]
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
			v += sin(t * TAU * f) + 0.3 * sin(t * TAU * f * 1.003)  # leve desafinação = coro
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


## Externo: grilos (bipes agudos em rajadas), sapos ao longe e um vento bem baixo.
func _amb_exterior() -> PackedFloat32Array:
	var dur := 8.0
	var b := _buf(dur)
	var y := 0.0
	for i in b.size():
		var t := float(i) / RATE
		y += 0.004 * (randf_range(-1, 1) - y)
		var wind := y * 1.5
		# Grilo 1: 3 bipes rápidos a cada 0,8 s; grilo 2: outro ritmo e tom.
		var c1 := sin(t * TAU * 4400.0) * (1.0 if fmod(t, 0.8) < 0.15 and fmod(t, 0.05) < 0.03 else 0.0)
		var c2 := sin(t * TAU * 3900.0) * (1.0 if fmod(t + 0.3, 1.0) < 0.2 and fmod(t, 0.04) < 0.022 else 0.0)
		# Sapo: "croc" grave a cada 2 s.
		var ft := fmod(t, 2.0)
		var frog := sin(t * TAU * (180.0 + 40.0 * sin(t * TAU * 25.0))) * exp(-ft * 9.0) if ft < 0.3 else 0.0
		b[i] = wind + c1 * 0.05 + c2 * 0.035 + frog * 0.12
	return b


## Interno: zumbido de cômodo fechado + madeira rangendo duas vezes no loop.
func _amb_interior() -> PackedFloat32Array:
	var dur := 12.0
	var b := _buf(dur)
	var y := 0.0
	for i in b.size():
		var t := float(i) / RATE
		y += 0.002 * (randf_range(-1, 1) - y)
		var v := y * 2.5 + sin(t * TAU * 60.0) * 0.015
		for c in [3.0, 8.5]:
			var ct: float = t - c
			if ct > 0.0 and ct < 0.9:
				var f := 300.0 + 120.0 * sin(ct * 7.0)
				v += signf(sin(ct * TAU * f)) * 0.03 * sin(ct / 0.9 * PI) * (0.5 + 0.5 * sin(ct * TAU * 23.0))
		b[i] = v
	return _lowpass(b, 0.35)


## Cativeiro: goteira (bipes que caem de tom) + zumbido elétrico da lâmpada.
func _amb_captivity() -> PackedFloat32Array:
	var dur := 6.0
	var b := _buf(dur)
	var drops := [0.4, 1.9, 2.6, 4.1, 5.2]
	for i in b.size():
		var t := float(i) / RATE
		var v := sin(t * TAU * 50.0) * 0.03 + sin(t * TAU * 100.0) * 0.015
		for d in drops:
			var dt: float = t - d
			if dt > 0.0 and dt < 0.25:
				v += sin(dt * TAU * (1400.0 - dt * 3000.0)) * exp(-dt * 30.0) * 0.25
		b[i] = v
	return b


func _engine_loop() -> PackedFloat32Array:
	var dur := 2.0
	var b := _buf(dur)
	var phase := 0.0
	for i in b.size():
		phase += 32.0 / RATE  # 32 Hz cabe inteiro em 2 s
		b[i] = signf(sin(phase * TAU)) * 0.25 + randf_range(-1, 1) * 0.12
	return _lowpass(b, 0.08)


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
