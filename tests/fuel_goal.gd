class_name FuelGoal
extends RefCounted
## Yakit hedefi — yalnizca OLCUM ARACI, oyun kurali degil (docs/05 A1, D5b).
##
## Ara perdelerde zafer ya da kilometre tasi yoktur. Bu olcut eskiden
## scenario.json "victory" blogunda oyunun icindeydi; artik yalnizca testler ve
## denge raporu kullanir: "referans cozum su kadar surede tam uretime ulasir mi,
## tahliyesiz/bataryasiz cesitlemeler takilir mi?"
##
## Kural eskisiyle birebir aynidir, boylece denge sayilari karsilastirilabilir:
## son bir oyun-saatindeki yakit uretimi RATE_PER_HOUR'a ulasmali, irtifa
## MIN_ALTITUDE'un ustunde kalmali ve bu durum SUSTAIN_TICKS tick kesintisiz
## surmeli. Oyuncu eylemi sayaci sifirlar (sifir mudahale ile surdurulmeli).
## Olcum penceresi dolmadan (ilk saat) sayilmaz.

const RESOURCE := "propellant"
const RATE_PER_HOUR := 40000      ## birim / oyun-saati (40 kg)
const SUSTAIN_TICKS := 90
const MIN_ALTITUDE := 390000      ## metre

var reached := false
var reached_tick := -1
var rate := 0                     ## son bir saatteki uretim
var sustain := 0
var _window: Array[int] = []


func _init() -> void:
	_window.resize(Fixed.TICKS_PER_HOUR)
	_window.fill(0)


## Basarili bir oyuncu eyleminden sonra cagrilir.
func on_action() -> void:
	sustain = 0


## Dakikada uretilen yakit: calisan sureclerin hizindan.
func _made(sim: Sim) -> int:
	var n := 0
	for m in sim.modules:
		if m.pace > 0 and not m.alt:
			var p := sim.proc_of(m, false)
			if p != null and p.outputs.has(RESOURCE):
				n += int(p.outputs[RESOURCE]) * m.pace / 1000 / p.cycle_ticks
	return n


## Her sim.step() sonrasinda cagrilir.
func observe(sim: Sim) -> void:
	if reached:
		return
	var slot := sim.tick % Fixed.TICKS_PER_HOUR
	var made := _made(sim)
	rate += made - _window[slot]
	_window[slot] = made
	if sim.tick < Fixed.TICKS_PER_HOUR:
		sustain = 0
		return
	# Yorungeden dusen bir istasyon basarili sayilmaz.
	if rate >= RATE_PER_HOUR and sim.altitude >= MIN_ALTITUDE:
		sustain += 1
		if sustain >= SUSTAIN_TICKS:
			reached = true
			reached_tick = sim.tick
	else:
		sustain = 0


## Replay.execute gibi kaydi bastan kosturur; hedefe ulasilinca DURUR (denge
## olculeri hedef anindaki durumu ister). Kosuyu dondurur, sonuc bu nesnededir.
func run(content: ContentDb, rep: Replay, max_ticks: int) -> Sim:
	var sim := Sim.new(content, "", null, rep.start_id)
	var idx := 0
	while sim.tick < max_ticks and not reached:
		while idx < rep.actions.size() and int(rep.actions[idx]["tick"]) <= sim.tick:
			if sim.apply_action(rep.actions[idx]["action"]):
				on_action()
			idx += 1
		sim.step()
		observe(sim)
	return sim
