extends Node
## All waveforms and the original Ash Road motif are synthesized offline.
const RATE := 22050
var music: AudioStreamPlayer
var effects: Array[AudioStreamPlayer] = []
var tracks: Dictionary = {}
var cues: Dictionary = {}
var next_voice := 0
var battle_mode := false
var combat_paused := false
var backgrounded := false

func _ready() -> void:
	music = AudioStreamPlayer.new()
	add_child(music)
	for i in range(3):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		effects.append(voice)
	Preferences.changed.connect(_volumes)
	_volumes()
	set_battle(false)

func _volumes() -> void:
	music.volume_db = linear_to_db(maxf(.0001,float(Preferences.values.music)/100.0))
	if Preferences.values.music==0: music.stop()
	elif not music.playing: set_battle(battle_mode)
	for voice in effects:
		voice.volume_db = linear_to_db(maxf(.0001,float(Preferences.values.effects)/100.0))

func set_battle(active: bool) -> void:
	battle_mode = active
	if not active: set_combat_paused(false)
	if DisplayServer.get_name()=="headless" or Preferences.values.music==0: return
	if music.playing and tracks.get(active)==music.stream: return
	if not tracks.has(active): tracks[active] = make_music(active)
	music.stream = tracks[active]
	music.play()
	_apply_pause()

func set_combat_paused(active: bool) -> void:
	combat_paused=active
	_apply_pause()

func audio_suspended() -> bool:
	return backgrounded or combat_paused

func _apply_pause() -> void:
	if is_instance_valid(music): music.stream_paused=audio_suspended()
	for voice in effects: voice.stream_paused=audio_suspended()

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED:
		backgrounded=true
		_apply_pause()
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		backgrounded=false
		_apply_pause()

func cue(kind: String) -> void:
	if DisplayServer.get_name()=="headless" or Preferences.values.effects==0 or backgrounded or combat_paused: return
	if not cues.has(kind):
		cues[kind] = make_cue(kind)
	var voice: AudioStreamPlayer = effects[next_voice]
	next_voice = (next_voice+1)%effects.size()
	voice.stream = cues[kind]
	voice.play()

func _wav(pcm: PackedByteArray, looped: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = pcm.size()/2
	return stream

func make_music(active: bool) -> AudioStreamWAV:
	# Written for Eirvald: minor pentatonic melody over a changing drone.
	var melody := [57,60,64,62,60,57,55,57,53,57,60,62,64,60,55,57]
	var step := .38 if active else .62
	var length := roundi(RATE*step*melody.size())
	var pcm := PackedByteArray()
	pcm.resize(length*2)
	for i in range(length):
		var t := float(i)/RATE
		var beat := mini(melody.size()-1,int(t/step))
		var age := t-beat*step
		var freq := 440.0*pow(2.0,(melody[beat]-69)/12.0)
		var root_note: int = [45,45,41,43][beat/4]
		var bass := 440.0*pow(2.0,(root_note-69)/12.0)
		var env := minf(1,age/.025)*exp(-age*4.5)*minf(1,(step-age)/.035)
		var edge := minf(1,age/.05)*minf(1,(step-age)/.05)
		var value := (sin(TAU*freq*age)+.27*sin(TAU*freq*2*age))*.075*env
		value += (sin(TAU*bass*age)+.2*sin(TAU*bass*1.5*age))*.045*edge
		if active and beat%2==0:
			value += sin(TAU*(68*age-20*age*age))*.12*exp(-age*18)*minf(1,age/.01)
		pcm.encode_s16(i*2,roundi(clampf(value,-1,1)*32767))
	return _wav(pcm,true)

func make_cue(kind: String) -> AudioStreamWAV:
	var duration := .22
	var frequency := 360.0
	match kind:
		"strike": frequency = 115.0
		"bow": frequency = 660.0
		"guard": frequency = 200.0
		"gate": frequency = 75.0; duration = .32
		"order": frequency = 280.0
		"victory": frequency = 440.0; duration = .65
		"defeat": frequency = 165.0; duration = .55
		"trade": frequency = 720.0
	var count := roundi(duration*RATE)
	var pcm := PackedByteArray()
	pcm.resize(count*2)
	for i in range(count):
		var t := float(i)/RATE
		var env := minf(1,t/.008)*exp(-t*7)*minf(1,(duration-t)/.03)
		var harmonic := sin(TAU*frequency*t)+.3*sin(TAU*frequency*2.7*t)
		if kind=="victory": harmonic += .45*sin(TAU*frequency*1.5*t)
		if kind in ["strike","guard","gate","bow"]:
			harmonic += .35*sin(TAU*(1700*t+73*t*t))
		pcm.encode_s16(i*2,roundi(clampf(harmonic*.19*env,-1,1)*32767))
	return _wav(pcm,false)
