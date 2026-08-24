class_name SliceSolution
extends RefCounted
## Dikey dilimin TASARLANAN asgari cozumu, replay bicimindeki referans kosu.
##
## Hem determinizm hem denge testleri bunu kullanir. data/ icindeki sayilar
## bozuldugunda once bu test kirilir — denge regresyonlarinin erken uyarisi.
##
## Yerlesim (kontrol modulu merkezde, x doguya y guneye artar):
##
##                       [Tahliye]
##                       [Montaj]
##   [Itici][Omurga]--[Omurga]--[Omurga]--[KONTROL]--[Omurga]--[Omurga]--[Elektroliz]--[Yakit]
##          Bat/Bat    Panel x2  Panel x2      |      Rad x2   Su/Gaz tanki
##                                        [Docking]
##                                        [Kriyo Tank]
##
## Insa sirasi = oncelik sirasi (tersane sinirli). Montaj tezgahi ilk sirada:
## bir insaat suresi harcayip kalan 21 modulu iki kanaldan yurutmek daha hizli.

## Modul id'leri atama sirasina gore olusur; kok modul her zaman 1'dir.
const CONTROL := 1
const ASSEMBLER := 2
const TRUSS_W1 := 3
const TRUSS_E1 := 4
const DOCKING := 5
const TRUSS_W2 := 6
const TRUSS_W3 := 9
const TRUSS_E2 := 15
const ELECTROLYZER := 20


static func build(with_vent: bool = true) -> Replay:
	var r := Replay.new()
	r.scenario_id = "vs_safak"
	r.seed_value = 20260823

	# Kontrol modulunun dort portu: montaj, iki omurga koluna ayrilma, docking.
	_attach(r, CONTROL, "n", "assembler")        # 2
	_attach(r, CONTROL, "w", "truss")            # 3
	_attach(r, CONTROL, "e", "truss")            # 4
	_attach(r, CONTROL, "s", "docking")          # 5

	# Bati kolu: guc (panel + batarya) ve itici
	_attach(r, TRUSS_W1, "w", "truss")           # 6
	_attach(r, TRUSS_W1, "n", "solar")           # 7
	_attach(r, TRUSS_W1, "s", "solar")           # 8
	_attach(r, TRUSS_W2, "w", "truss")           # 9
	_attach(r, TRUSS_W2, "n", "solar")           # 10
	_attach(r, TRUSS_W2, "s", "solar")           # 11
	_attach(r, TRUSS_W3, "n", "battery")         # 12
	_attach(r, TRUSS_W3, "s", "battery")         # 13
	_attach(r, TRUSS_W3, "w", "thruster")        # 14

	# Dogu kolu: isi atimi, depolama ve uretim zinciri
	_attach(r, TRUSS_E1, "e", "truss")           # 15
	_attach(r, TRUSS_E1, "n", "radiator")        # 16
	_attach(r, TRUSS_E1, "s", "radiator")        # 17
	_attach(r, TRUSS_E2, "n", "tank_water")      # 18
	_attach(r, TRUSS_E2, "s", "tank_gas")        # 19
	_attach(r, TRUSS_E2, "e", "electrolyzer")    # 20
	_attach(r, ELECTROLYZER, "e", "propellant_plant")  # 21

	# Kriyo tank docking'in altina, tahliye montajin ustune
	_attach(r, DOCKING, "s", "tank_cryo")        # 22
	if with_vent:
		_attach(r, ASSEMBLER, "n", "o2_vent")    # 23
	return r


static func _attach(r: Replay, parent_id: int, dir: String, module_id: String) -> void:
	r.record(0, { "type": "attach", "parent": parent_id, "dir": dir, "module": module_id })
