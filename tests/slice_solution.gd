class_name SliceSolution
extends RefCounted
## Dikey dilimin TASARLANAN asgari cozumu, replay bicimindeki referans kosu.
##
## Hem determinizm hem denge testleri bunu kullanir. data/ icindeki sayilar
## bozuldugunda once bu test kirilir — denge regresyonlarinin erken uyarisi.
##
## Zincir:  2x sevkiyat -> 2x elektrolizor -> 1x depo,  fazla O2 -> tahliye
## Enerji:  5x gunes paneli (2 x 5000 + 500 = 10500 Wh/tick < 12500)

## Dugum id'leri insa sirasina gore atanir (Sim._next_node_id).
const N_LAUNCH_A := 1
const N_LAUNCH_B := 2
const N_SOLAR_1 := 3
const N_ELEC_A := 8
const N_ELEC_B := 9
const N_DEPOT := 10
const N_VENT := 11


## with_vent=false, O2 tahliyesi olmayan varyanti verir. Bu varyantin
## KAZANAMAMASI gerekir: fazla oksijen tamponu doldurur, geri basincla
## elektrolizorler durur ve zincir kitlenir. Dilimin merkez gerilimi budur.
static func build(with_vent: bool = true) -> Replay:
	var r := Replay.new()
	r.scenario_id = "vs_bootstrap"
	r.seed_value = 20260823

	# Insa sirasi = oncelik sirasi (tersane ayni anda 2 insaat yurutur).
	_build(r, "water_launch")
	_build(r, "water_launch")
	for _i in 5:
		_build(r, "solar_array")
	_build(r, "electrolyzer")
	_build(r, "electrolyzer")
	_build(r, "propellant_depot")
	if with_vent:
		_build(r, "o2_vent")

	# Su hatti
	_connect(r, N_LAUNCH_A, N_ELEC_A, "water")
	_connect(r, N_LAUNCH_B, N_ELEC_B, "water")
	# Hidrojen: tamami depoya
	_connect(r, N_ELEC_A, N_DEPOT, "h2")
	_connect(r, N_ELEC_B, N_DEPOT, "h2")
	# Oksijen: once depo (6:1 karisim), artan tahliyeye.
	# Kenar sirasi onemlidir — tasima kenar id sirasinda calisir.
	_connect(r, N_ELEC_A, N_DEPOT, "o2")
	_connect(r, N_ELEC_B, N_DEPOT, "o2")
	if with_vent:
		_connect(r, N_ELEC_A, N_VENT, "o2")
		_connect(r, N_ELEC_B, N_VENT, "o2")
	return r


static func _build(r: Replay, process_id: String) -> void:
	r.record(0, { "type": "build", "process": process_id })


static func _connect(r: Replay, from_id: int, to_id: int, resource: String) -> void:
	r.record(0, { "type": "connect", "from": from_id, "to": to_id, "resource": resource })
