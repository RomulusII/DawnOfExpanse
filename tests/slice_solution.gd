class_name SliceSolution
extends RefCounted
## Dikey dilimin TASARLANAN asgari cozumu, replay bicimindeki referans kosu.
##
## Hem determinizm hem denge testleri bunu kullanir. data/ icindeki sayilar
## bozuldugunda once bu test kirilir — denge regresyonlarinin erken uyarisi.
##
## Yerlesim (kontrol merkezde; x doguya, y guneye artar):
##
##                                  [Ambar]
##                                  [Docking]        <- oyun bunlarla baslar
##   [Itici][Omurga][Omurga][Omurga][KONTROL][Omurga][Omurga][Elektroliz][Yakit][Tahliye]
##          Bat x2  Panel x2 Panel x2       [Montaj]  Rad x2  Su/Gaz tanki
##                                          [Kriyo]
##
## Insa sirasi = oncelik sirasi (tersane sinirli). Montaj tezgahi ilk sirada:
## bir insaat suresi harcayip kalan 21 modulu iki kanaldan yurutmek daha hizli.
##
## Siparisler parti halinde verilir. Tek seferde hepsini ismarlamak ise yaramaz:
## kargo depoya sigmazsa dok kilitlenir ve arkadaki siparisler de bekler.

const CONTROL := 1
const DOCKING := 2
const ASSEMBLER := 3
const TRUSS_E1 := 4
const TRUSS_W1 := 5
const TRUSS_W2 := 9
const TRUSS_W3 := 12
const TRUSS_E2 := 18
const ELECTROLYZER := 21
const PLANT := 22
const VENT := 23
const CRYO := 24


static func build(with_vent: bool = true) -> Replay:
	var r := Replay.new()
	r.scenario_id = "vs_safak"
	r.seed_value = 20260823

	# --- tasarim: kontrolun uc bos komsusu (docking kuzeyde hazir geliyor)
	_attach(r, CONTROL, "s", "assembler")            # 3
	_attach(r, CONTROL, "e", "truss")                # 4
	_attach(r, CONTROL, "w", "truss")                # 5
	_attach(r, DOCKING, "n", "warehouse")            # 6

	# Bati kolu: guc ve itici
	_attach(r, TRUSS_W1, "n", "solar")               # 7
	_attach(r, TRUSS_W1, "s", "solar")               # 8
	_attach(r, TRUSS_W1, "w", "truss")               # 9
	_attach(r, TRUSS_W2, "n", "solar")               # 10
	_attach(r, TRUSS_W2, "s", "solar")               # 11
	_attach(r, TRUSS_W2, "w", "truss")               # 12
	_attach(r, TRUSS_W3, "n", "battery")             # 13
	_attach(r, TRUSS_W3, "s", "battery")             # 14
	_attach(r, TRUSS_W3, "w", "thruster")            # 15

	# Dogu kolu: isi atimi, depolama, uretim zinciri
	_attach(r, TRUSS_E1, "n", "radiator")            # 16
	_attach(r, TRUSS_E1, "s", "radiator")            # 17
	_attach(r, TRUSS_E1, "e", "truss")               # 18
	_attach(r, TRUSS_E2, "n", "tank_water")          # 19
	_attach(r, TRUSS_E2, "s", "tank_gas")            # 20
	_attach(r, TRUSS_E2, "e", "electrolyzer")        # 21
	_attach(r, ELECTROLYZER, "e", "propellant_plant")  # 22
	if with_vent:
		_attach(r, PLANT, "e", "o2_vent")            # 23
	_attach(r, ASSEMBLER, "s", "tank_cryo")          # 24

	# --- tasarimi onayla: moduller malzeme kuyruguna girer
	r.record(0, { "type": "commit" })

	# --- tedarik takvimi
	#
	# Parti buyuklugunu DEPO KAPASITESI belirler, para degil: sigmayan kargo
	# dokta bekler ve limani kilitler. Ilk parti bu yuzden kontrol modulunun
	# kucuk ambarina gore olculur; buyuk parti ancak Yuk Ambari kurulunca gelir.
	_order(r, 0, { "struct": 40, "mech": 25, "elec": 24 })
	_order(r, 35, { "struct": 68 })
	# Su ancak tanki kurulduktan sonra ismarlanir, yoksa inecek yer bulamaz.
	# Sevkiyat basina sabit kargo ucreti buyuk parti ismarlamayi odullendirir.
	_order(r, 55, { "water": 120000 })
	_order(r, 175, { "water": 120000 })
	return r


static func _attach(r: Replay, parent_id: int, dir: String, module_id: String) -> void:
	r.record(0, { "type": "attach", "parent": parent_id, "dir": dir, "module": module_id })


static func _order(r: Replay, at_tick: int, items: Dictionary) -> void:
	r.record(at_tick, { "type": "order", "supplier": "earth", "items": items })
