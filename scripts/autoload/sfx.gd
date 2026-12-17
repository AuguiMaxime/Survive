extends Node
## Sons du jeu, tous fabriqués par le code au lancement (aucun fichier audio).
## Sfx.play("pistol", position) joue un son placé dans le monde ;
## sans position, le son est joué « dans les oreilles » (interface).
## Les ambiances (pluie, vent nocturne) suivent la météo et l'heure.

const RATE := 22050
const POOL_2D := 16
const POOL_UI := 6
const SETTINGS_PATH := "user://settings.cfg"

var muted := false

var _streams := {}
var _pool_2d: Array[AudioStreamPlayer2D] = []
var _pool_ui: Array[AudioStreamPlayer] = []
var _next_2d := 0
var _next_ui := 0
var _last_played := {}
var _rain: AudioStreamPlayer
var _night: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_sounds()
	for i in POOL_2D:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 1400.0
		p.attenuation = 1.5
		add_child(p)
		_pool_2d.append(p)
	for i in POOL_UI:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool_ui.append(p)
	_rain = _make_loop("rain")
	_night = _make_loop("night")
	_load_settings()


## Joue un son. pos : Vector2 (dans le monde) ou null (interface).
## min_interval : évite qu'un même son se répète trop (gémissements...).
func play(sound: String, pos: Variant = null, volume_db := 0.0, min_interval := 0.0) -> void:
	if muted or not _streams.has(sound):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if min_interval > 0.0 and now - float(_last_played.get(sound, -100.0)) < min_interval:
		return
	_last_played[sound] = now
	if pos is Vector2:
		var p := _pool_2d[_next_2d]
		_next_2d = (_next_2d + 1) % POOL_2D
		p.stream = _streams[sound]
		p.global_position = pos
		p.volume_db = volume_db
		p.pitch_scale = randf_range(0.92, 1.08)
		p.play()
	else:
		var p := _pool_ui[_next_ui]
		_next_ui = (_next_ui + 1) % POOL_UI
		p.stream = _streams[sound]
		p.volume_db = volume_db
		p.pitch_scale = 1.0
		p.play()


func _exit_tree() -> void:
	for child in get_children():
		if child.has_method("stop"):
			child.stop()
			child.stream = null


func set_muted(value: bool) -> void:
	muted = value
	AudioServer.set_bus_mute(0, muted)
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("audio", "muted", muted)
	config.save(SETTINGS_PATH)


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		muted = bool(config.get_value("audio", "muted", false))
	AudioServer.set_bus_mute(0, muted)


func _process(delta: float) -> void:
	var in_game := SaveManager.game != null and is_instance_valid(SaveManager.game)
	var rain_target := -80.0
	var night_target := -80.0
	if in_game:
		if Weather.is_raining():
			rain_target = -8.0 if Weather.state == "storm" else -13.0
		night_target = lerpf(-12.0, -80.0, GameTime.daylight())
	_fade(_rain, rain_target, delta)
	_fade(_night, night_target, delta)


func _fade(player: AudioStreamPlayer, target_db: float, delta: float) -> void:
	player.volume_db = move_toward(player.volume_db, target_db, delta * 20.0)
	if player.volume_db > -60.0 and not player.playing:
		player.play()
	elif player.volume_db <= -60.0 and player.playing:
		player.stop()


func _make_loop(sound: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _streams[sound]
	p.volume_db = -80.0
	add_child(p)
	return p


# --- Synthèse -----------------------------------------------------------------

func _build_sounds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_streams["pistol"] = _wav(_gunshot(rng, 0.28, 32.0, 140.0, 0.9))
	_streams["shotgun"] = _wav(_gunshot(rng, 0.5, 13.0, 80.0, 1.0))
	_streams["turret"] = _wav(_gunshot(rng, 0.18, 45.0, 220.0, 0.6))
	_streams["click"] = _wav(_tone(0.04, 1400.0, 1400.0, 60.0, 0.4, true))
	_streams["swing"] = _wav(_swing(rng))
	_streams["hit"] = _wav(_impact(rng, 0.14, 85.0, 0.9))
	_streams["chop"] = _wav(_impact(rng, 0.16, 320.0, 0.7))
	_streams["hurt"] = _wav(_tone(0.28, 420.0, 180.0, 9.0, 0.6, false, 18.0))
	_streams["groan"] = _wav(_groan(rng, 0.9, 72.0, 60.0))
	_streams["groan_big"] = _wav(_groan(rng, 1.3, 48.0, 36.0))
	_streams["zombie_death"] = _wav(_groan(rng, 0.6, 90.0, 40.0))
	_streams["pickup"] = _wav(_tone(0.1, 880.0, 1320.0, 25.0, 0.4))
	_streams["craft"] = _wav(_knocks(rng, 3, 640.0))
	_streams["build"] = _wav(_knocks(rng, 4, 380.0))
	_streams["door"] = _wav(_creak())
	_streams["levelup"] = _wav(_arpeggio([523.0, 659.0, 784.0, 1047.0]))
	_streams["horde"] = _wav(_horn())
	_streams["thunder"] = _wav(_thunder(rng))
	_streams["eat"] = _wav(_knocks(rng, 2, 220.0))
	_streams["engine"] = _wav(_tone(0.8, 50.0, 95.0, 1.5, 0.5, true, 7.0))
	_streams["plane"] = _wav(_tone(3.0, 120.0, 85.0, 0.5, 0.35, false, 3.0))
	var rain := _wav(_noise_loop(rng, 2.0, 0.55, 0.32, 0.0))
	rain.loop_mode = AudioStreamWAV.LOOP_FORWARD
	rain.loop_end = int(RATE * 2.0)
	_streams["rain"] = rain
	var night := _wav(_noise_loop(rng, 3.0, 0.04, 0.5, 0.5))
	night.loop_mode = AudioStreamWAV.LOOP_FORWARD
	night.loop_end = int(RATE * 3.0)
	_streams["night"] = night


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


func _buffer(seconds: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(int(RATE * seconds))
	return s


## Détonation : souffle de bruit + coup grave.
func _gunshot(rng: RandomNumberGenerator, length: float, decay: float, low_freq: float, gain: float) -> PackedFloat32Array:
	var s := _buffer(length)
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var noise := rng.randf_range(-1.0, 1.0)
		lp += 0.35 * (noise - lp)
		var body := sin(TAU * low_freq * t * (1.0 - t)) * exp(-t * decay * 0.7)
		s[i] = (noise * exp(-t * decay * 2.5) * 0.6 + lp * exp(-t * decay) * 0.8 + body * 0.7) * gain
	return s


func _tone(length: float, f0: float, f1: float, decay: float, gain: float, square := false, vibrato := 0.0) -> PackedFloat32Array:
	var s := _buffer(length)
	var phase := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var f := lerpf(f0, f1, t / length) + sin(TAU * vibrato * t) * 15.0
		phase += TAU * f / RATE
		var v := sin(phase)
		if square:
			v = signf(v)
		s[i] = v * exp(-t * decay) * gain * minf(1.0, t * 400.0)
	return s


func _swing(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var length := 0.2
	var s := _buffer(length)
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		lp += lerpf(0.05, 0.3, t / length) * (rng.randf_range(-1.0, 1.0) - lp)
		s[i] = lp * sin(PI * t / length) * 1.4
	return s


func _impact(rng: RandomNumberGenerator, length: float, freq: float, gain: float) -> PackedFloat32Array:
	var s := _buffer(length)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = (sin(TAU * freq * t) * exp(-t * 30.0) + rng.randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.5) * gain
	return s


## Gémissement : dent de scie grave qui tremble, filtrée.
func _groan(rng: RandomNumberGenerator, length: float, f0: float, f1: float) -> PackedFloat32Array:
	var s := _buffer(length)
	var phase := 0.0
	var lp := 0.0
	var wobble := rng.randf_range(4.0, 7.0)
	for i in s.size():
		var t := float(i) / RATE
		var f := lerpf(f0, f1, t / length) * (1.0 + 0.06 * sin(TAU * wobble * t))
		phase = fmod(phase + f / RATE, 1.0)
		var saw := phase * 2.0 - 1.0 + rng.randf_range(-0.15, 0.15)
		lp += 0.08 * (saw - lp)
		var env := sin(PI * t / length)
		s[i] = lp * env * 1.6
	return s


func _knocks(rng: RandomNumberGenerator, count: int, freq: float) -> PackedFloat32Array:
	var gap := 0.13
	var s := _buffer(gap * count + 0.1)
	for k in count:
		var start := int(k * gap * RATE)
		for j in int(0.09 * RATE):
			var t := float(j) / RATE
			s[start + j] += (sin(TAU * freq * t) * exp(-t * 45.0) + rng.randf_range(-1.0, 1.0) * exp(-t * 90.0) * 0.4) * 0.7
	return s


func _creak() -> PackedFloat32Array:
	var length := 0.35
	var s := _buffer(length)
	var phase := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var f := 170.0 + 60.0 * sin(TAU * 3.0 * t) + 40.0 * sin(TAU * 23.0 * t)
		phase = fmod(phase + f / RATE, 1.0)
		s[i] = (phase * 2.0 - 1.0) * sin(PI * t / length) * 0.25
	return s


func _arpeggio(notes: Array) -> PackedFloat32Array:
	var step := 0.09
	var s := _buffer(step * notes.size() + 0.25)
	for k in notes.size():
		var start := int(k * step * RATE)
		for j in int(0.3 * RATE):
			if start + j >= s.size():
				break
			var t := float(j) / RATE
			s[start + j] += sin(TAU * float(notes[k]) * t) * exp(-t * 9.0) * 0.35
	return s


func _horn() -> PackedFloat32Array:
	var length := 1.6
	var s := _buffer(length)
	var phase := 0.0
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		phase = fmod(phase + 98.0 / RATE, 1.0)
		var saw := phase * 2.0 - 1.0
		lp += 0.06 * (saw - lp)
		var env := minf(1.0, t * 3.0) * minf(1.0, (length - t) * 3.0)
		s[i] = (lp * 1.5 + sin(TAU * 49.0 * t) * 0.4) * env * 0.8
	return s


func _thunder(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var length := 2.2
	var s := _buffer(length)
	var lp := 0.0
	var lp2 := 0.0
	for i in s.size():
		var t := float(i) / RATE
		lp += 0.03 * (rng.randf_range(-1.0, 1.0) - lp)
		lp2 += 0.02 * (lp - lp2)
		var env := exp(-t * 1.6) * (0.7 + 0.3 * sin(TAU * 2.5 * t))
		s[i] = lp2 * env * 9.0
	return s


## Bruit filtré en boucle : pluie (aigu) ou vent (grave, qui ondule).
func _noise_loop(rng: RandomNumberGenerator, length: float, cutoff: float, gain: float, sway: float) -> PackedFloat32Array:
	var s := _buffer(length)
	var lp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		lp += cutoff * (rng.randf_range(-1.0, 1.0) - lp)
		var mod := 1.0 - sway * 0.5 * (1.0 + sin(TAU * t / length))
		s[i] = lp * gain * mod * (1.0 / sqrt(cutoff) if cutoff < 0.1 else 1.0)
	# Fondu aux extrémités pour une boucle sans clic.
	var fade := int(0.05 * RATE)
	for i in fade:
		var k := float(i) / fade
		s[i] *= k
		s[s.size() - 1 - i] *= k
	return s
