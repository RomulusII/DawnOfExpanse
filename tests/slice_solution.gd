class_name SliceSolution
extends RefCounted
## Dikey dilimin TASARLANAN asgari cozumu, replay bicimindeki referans kosu.
##
## Hem determinizm hem denge testleri bunu kullanir. data/ icindeki sayilar
## bozuldugunda once bu test kirilir — denge regresyonlarinin erken uyarisi.
##
## Yerlesim (kontrol merkezde; x doguya, y guneye artar). docs/08 kurallarina
## uyar: basincli govde (kontrol + dok) yalnizca omurgaya baglanir, agir
## ekipman omurgaya ya da birbirine, paneller ve radyatorler yalnizca omurgaya
## ya da kendi turune; dok, itici ve tahliyenin bir yani bos kalir.
##
##            x: -4     -3      -2      -1      0       1       2       3       4       5
##   y -2:            [Panel]                                [Rad]
##   y -1:            [Panel]                [Docking]       [Rad]
##   y -1:                                                                  [Rad2]
##   y  0:   [Itici][Omurga][Omurga][Omurga][KONTROL][Omurga][Omurga][YakitU][Omurga]
##   y  1:            [Panel]        [Bat]           [Omurga][Ambar] [Su]    [O2]    [Kriyo]
##   y  2:            [Panel]                        [Bat]           [Robot]
##
## Montaj tezgahi gemi insa lisansiyla acilir (docs/13); baslangicta guney
## kolu duz bir omurgadir. Ambar ve batarya ona asilir.
##
## Isgucu robottur (kontrat 2026-12-10'da kalkti): robot istasyonu once kurulur,
## sonra dort robot uretilir; us ~1700 tick'te yakit hedefine varir.
##
## Siparisler parti halinde verilir. Tek seferde hepsini ismarlamak ise yaramaz:
## kargo depoya sigmazsa dok kilitlenir ve arkadaki siparisler de bekler.
##
## Kapsul 300 kg tasir; yapi elemani 20, mekanizma 4, elektronik 1 kg'dir
## (docs/05, 2026-12-31 karar 6). Bu yuzden yapi elemani kapsul kapsul gelir:
## bir kapsule 15 adet sigar, usun 122 yapi elemani dokuz kapsul ister.

const CONTROL := 1
const DOCKING := 2
const TRUSS_E1 := 3
const TRUSS_S := 4
const TRUSS_W1 := 5
const WAREHOUSE := 6
const TRUSS_W2 := 7
const TRUSS_W3 := 8
const SOLAR_N := 9
const SOLAR_S := 10
const TRUSS_E2 := 16
const RADIATOR := 17
const TANK_WATER := 19
const TANK_GAS := 20
const ELECTROLYZER := 21    ## Yakit Unitesi (kimligi electrolyzer)
const PLANT := 22           ## omurga (eskiden ayri yakit isleme)
const VENT := 23            ## ek radyator (eskiden O2 tahliyesi)
const CRYO := 24
## Robot istasyonu kurulup robot partisi indikten sonra dort robotun uretildigi tick.
const ROBOTS_AT := 250
## Bir kapsule sigan yapi elemani (300 kg / 20 kg).
const CAPSULE_STRUCT := 15


## Robot istasyonunun id'si (ek radyatorsuz cozumde bir eksik).
static func robots_id(with_vent: bool = true) -> int:
	return 25 if with_vent else 24


static func build(with_vent: bool = true) -> Replay:
	var r := Replay.new()
	r.scenario_id = "vs_safak"
	r.seed_value = 20260823

	# --- tasarim: once guney omurgasi, sonra ambar
	_attach(r, CONTROL, "e", "truss")                # 3
	_attach(r, TRUSS_E1, "s", "truss")               # 4
	_attach(r, CONTROL, "w", "truss")                # 5
	_attach(r, TRUSS_S, "e", "warehouse")          # 6

	# Bati kolu: ucta panel kanatlari ve itici, govdeye yakin batarya
	_attach(r, TRUSS_W1, "w", "truss")               # 7
	_attach(r, TRUSS_W2, "w", "truss")               # 8
	_attach(r, TRUSS_W3, "n", "solar")               # 9
	_attach(r, TRUSS_W3, "s", "solar")               # 10
	_attach(r, SOLAR_N, "n", "solar")                # 11
	_attach(r, SOLAR_S, "s", "solar")                # 12
	_attach(r, TRUSS_W1, "s", "battery")             # 13
	_attach(r, TRUSS_S, "s", "battery")            # 14
	_attach(r, TRUSS_W3, "w", "thruster")            # 15

	# Dogu kolu: radyator kanadi, tanklar, uretim zinciri
	_attach(r, TRUSS_E1, "e", "truss")               # 16
	_attach(r, TRUSS_E2, "n", "radiator")            # 17
	_attach(r, RADIATOR, "n", "radiator")            # 18
	_attach(r, WAREHOUSE, "e", "tank_water")         # 19
	_attach(r, TANK_WATER, "e", "tank_gas")          # 20
	_attach(r, TRUSS_E2, "e", "electrolyzer")        # 21
	_attach(r, ELECTROLYZER, "e", "truss")           # 22
	if with_vent:
		_attach(r, PLANT, "n", "radiator")           # 23
	_attach(r, TANK_GAS, "e", "tank_cryo")           # 24 (radyatorsuzde 23)
	# Isgucu (docs/12 W6): kontrolun 2 robotu yalniz yavas kurar. Robot
	# istasyonu en sona eklenir (id'ler degismesin) ama insaatta one alinir;
	# kurulunca dort robot uretilir.
	_attach(r, TANK_WATER, "s", "robot_station")     # 25 (radyatorsuzde 24)

	# --- tasarimi onayla: moduller malzeme kuyruguna girer
	r.record(0, { "type": "commit" })
	r.record(0, { "type": "build_priority", "module": robots_id(with_vent), "to": 0 })

	# --- tedarik takvimi
	#
	# Parti buyuklugunu DEPO KAPASITESI belirler, para degil: sigmayan kargo
	# dokta bekler ve limani kilitler. Ilk parti bu yuzden kontrol modulunun
	# kucuk ambarina gore olculur; buyuk parti ancak Yuk Ambari kurulunca gelir.
	_order(r, 0, { "struct": 9, "mech": 25, "elec": 20 })
	for _i in 2:
		_order(r, 0, { "struct": CAPSULE_STRUCT })
	for _i in 5:
		_order(r, 35, { "struct": CAPSULE_STRUCT })
	# Su ancak tanki kurulduktan sonra ismarlanir, yoksa inecek yer bulamaz.
	# Sevkiyat basina sabit kargo ucreti buyuk parti ismarlamayi odullendirir.
	_order(r, 55, { "water": 120000 })
	# Robot istasyonu ve dort robotun bedeli (kucuk parti, kontrol ambarina sigar).
	_order(r, 120, { "struct": 8, "mech": 12, "elec": 16 })
	_order(r, 175, { "water": 120000 })
	# Eylemler tick sirasiyla kaydedilir (replay oynaticisi sirayi bozmaz).
	for _i in 4:
		r.record(ROBOTS_AT, { "type": "build_robot" })
	return r


static func _attach(r: Replay, parent_id: int, dir: String, module_id: String) -> void:
	r.record(0, { "type": "attach", "parent": parent_id, "dir": dir, "module": module_id })


static func _order(r: Replay, at_tick: int, items: Dictionary) -> void:
	r.record(at_tick, { "type": "order", "supplier": "earth", "items": items })
