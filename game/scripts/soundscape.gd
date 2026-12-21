extends Node

## A dedicated filtered bus for exterior machinery keeps avionics legible in the cabin.
const Session = preload("res://scripts/sortie.gd")
const Rig = preload("res://scripts/rig.gd")
const Profile = preload("res://scripts/profile.gd")
const LOOPS := ["rotor","wings","wind","storm","cabin","subsurface","field","horizon"]
const EXTERIOR := ["extend","fold","gear","land","hit","gun","enemy","launch","hunter","flare",
	"bay_open","bay_close","drop","lob","fracture","laser","blast","destroy","breach","tremor","absorb"]
const PANEL := ["alert","lock","inbound","select","ping","shield_on","shield_off","pass","ui","accept","back","win","lose"]
const GAINS := {"gun":.53,"laser":.44,"blast":.79,"destroy":.88,"tremor":.47,"breach":.83,
	"select":.53,"ui":.46,"accept":.6,"back":.49,"alert":.44,"lock":.42,"inbound":.61,
	"hit":.79,"enemy":.28,"shield_on":.47,"shield_off":.48,"absorb":.53,"land":.53}
const EXTERNAL_BUS := "Airframe"
const GAME_BUS := "FlightMix"
var filter := AudioEffectLowPassFilter.new()
var samples: Dictionary = {}
var loops: Dictionary = {}
var voices: Array[AudioStreamPlayer] = []
var controls: Profile
var gain := 1.
var mix_index := 0
var cooldown := 0.
var effect_count := 0
var cabin_blend := 0.
var age := 0.
var rng := RandomNumberGenerator.new()

func create(profile: Profile) -> void:
	controls=profile
	rng.seed=28413
	AudioServer.add_bus()
	mix_index=AudioServer.bus_count-1
	AudioServer.set_bus_name(mix_index,GAME_BUS)
	var limiter:=AudioEffectLimiter.new()
	limiter.ceiling_db=-1.36
	limiter.threshold_db=-.9
	AudioServer.add_bus_effect(mix_index,limiter)
	AudioServer.add_bus()
	var idx:=AudioServer.bus_count-1
	AudioServer.set_bus_name(idx,EXTERNAL_BUS)
	AudioServer.set_bus_send(idx,GAME_BUS)
	filter.cutoff_hz=17480.
	filter.resonance=.4
	AudioServer.add_bus_effect(idx,filter)
	for name_id in LOOPS+EXTERIOR+PANEL:
		var path: String="res://assets/sound/"+name_id+".ogg"
		var stream: AudioStreamOggVorbis=load(path)
		if stream==null:
			push_error("Sound resource missing: "+path)
			continue
		stream.loop=name_id in LOOPS
		samples[name_id]=stream
		if stream.loop:
			var player:=AudioStreamPlayer.new()
			player.name=name_id
			add_child(player)
			player.bus=GAME_BUS if name_id in ["cabin","horizon","field"] else EXTERNAL_BUS
			player.volume_db=-80.
			player.stream=stream
			loops[name_id]=player
	for i in 32:
		var p:=AudioStreamPlayer.new()
		p.name="Voice_%02d"%i
		add_child(p)
		voices.append(p)
	apply()

func apply() -> void:
	gain=pow(controls.options.volume*.01,1.5)
	AudioServer.set_bus_volume_db(mix_index,linear_to_db(maxf(.00001,gain)))
	AudioServer.set_bus_mute(mix_index,controls.options.volume==0)

func oneshot(id: String, level:=1., pitch:=1.) -> void:
	if not samples.has(id) or level<.006:
		return
	var player:=voices[0]
	for slot in voices:
		if not slot.playing:
			player=slot
			break
		if slot.volume_db<player.volume_db:
			player=slot
	var external:=id in EXTERIOR
	var dial: float=(controls.options.effects if external else controls.options.alerts)*.01
	var power: float=level*dial*GAINS.get(id,.64)
	if gain==0. or power<=.001:
		return
	player.stop()
	player.bus=EXTERNAL_BUS if external else GAME_BUS
	player.volume_db=linear_to_db(power)
	player.stream=samples[id]
	player.pitch_scale=clampf(pitch,.4,2.2)
	player.play()
	effect_count+=1

func handle(e: Dictionary, s: Session) -> void:
	var id: String=e.kind
	var amount:=1.
	var pitch:=1.
	if id=="servo":
		id="extend" if e.power>=.5 else "fold"
	if id in ["blast","enemy","breach","tremor"]:
		var d:=s.f.pos.distance_to(e.pos)
		amount=1./(1.+d*.0023)
	if id=="laser":
		if cooldown>0.:
			return
		cooldown=.091
	if id=="land":
		amount=clampf(.43+e.power*.056,.5,1.32)
	if id in EXTERIOR:
		pitch=rng.randf_range(.956,1.053)
	oneshot(id,amount,pitch)

func _blend(id: String, target: float, pitch: float, rate: float) -> void:
	var p: AudioStreamPlayer=loops[id]
	var level:=lerpf(db_to_linear(p.volume_db),target,rate)
	p.volume_db=linear_to_db(maxf(.00001,level))
	p.pitch_scale=lerpf(p.pitch_scale,clampf(pitch,.31,2.3),rate)
	if target>.0004 and not p.playing:
		p.play()
	elif target<.0001 and level<.0003 and p.playing:
		p.stop()

func render(s: Session,cam: Rig,delta: float,paused: bool,menu: bool) -> void:
	var f:=s.f
	var o:=controls.options
	var speed:=smoothstep(0.,216.,f.airspeed)
	var altitude:=smoothstep(90.,2600.,f.pos.y)
	var k:=1.-exp(-delta*8.)
	cooldown-=delta
	age+=delta
	cabin_blend=lerpf(cabin_blend,1. if cam.mode==Rig.PILOT and not menu else 0.,k)
	filter.cutoff_hz=lerpf(17200.,1580.,cabin_blend)
	var listener:=lerpf(1.,.52,cabin_blend)
	var play_gain:=.0 if paused or f.dead else (.213 if menu else 1.)
	var power: float=o.engine*.01*play_gain*listener*float(f.engine_running)
	var ambience: float=o.ambience*.01*play_gain*listener
	var music: float=o.music*.01*(.59 if menu else (.24 if s.mode==Session.CINEMA else 0.))
	var rate:=f.freq
	var air_force:=f.amplitude*2.6*minf(1.,rate*.66)
	var load:=smoothstep(1.3,4.1,f.g_load)*smoothstep(14.,80.,f.airspeed)
	var flutter:=absf(f.drive.differential)*.22+absf(f.drive.vane[0]-f.drive.vane[2])*.046
	var pulse:=.91+.085*cos(f.drive.phase[0]*2.)+.038*cos(f.drive.phase[3]*2.)
	var rumble: float=s.worm.rumble if s.worm else 0.
	_blend("rotor",power*(.18+.35*f.engine+load*.102),.67+f.engine*.74+speed*.086+load*.093+.17*float(f.overdrive)-.13*f.wings.vibration,k)
	_blend("wings",power*pulse*minf(.735,.032*f.span+.69*air_force+flutter),rate*.071+flutter*.33,k)
	_blend("wind",ambience*(.096+.44*speed+.095*altitude+.23*load),.73+.368*speed+.147*altitude+.19*load,k)
	_blend("storm",ambience*.81*s.storm,.76+.32*s.storm,k)
	_blend("cabin",cabin_blend*.284*play_gain*o.engine*.01,.97+.063*f.engine,k)
	_blend("field",.29*play_gain*o.effects*.01 if s.battle and s.battle.shield else 0.,1.,k)
	_blend("subsurface",rumble*.663*ambience,.906+.25*rumble,k)
	_blend("horizon",music,1.,1.-exp(-delta*1.28))

func silence() -> void:
	for voice in voices:
		voice.stop()
	cooldown=0.

func finish() -> void:
	silence()
	for p in loops.values():
		p.stop()
		p.stream=null
	for p in voices:
		p.stream=null
	samples.clear()

func _exit_tree() -> void:
	for id in [EXTERNAL_BUS,GAME_BUS]:
		var idx:=AudioServer.get_bus_index(id)
		if idx>0:
			AudioServer.remove_bus(idx)
