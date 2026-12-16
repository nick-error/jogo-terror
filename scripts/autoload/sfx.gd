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
	streams["coracao"] = _make(_heartbeat(), true)
	streams["vento"] = _make(_wind(), true)
	streams["drone"] = _make(_drone(), true)
	streams["metal"] = _make(_metal())
	streams["madeira"] = _make(_wood_break())
	streams["baque"] = _make(_thud())
	streams["respiro"] = _make(_breath())
	streams["motor"] = _make(_engine())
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
