extends SceneTree
## Zaman cizelgesinin hiz olcumu (docs/16): bir oyun haftasi kac ms surer?
##
##   godot --headless --path . --script res://tools/time_report.gd
##
## Usler tests/test_timeline.gd'den gelir: siparis, satis, insaat, bakim ve
## arastirmanin hepsi birden suruyor; gercek kosulardan agirdir.

const WEEKS := 4


func _initialize() -> void:
	var suite = load("res://tests/test_timeline.gd").new()
	suite.db = ContentLoader.new().load_all()
	for start in suite.db.scenario.starts.keys():
		_measure("baslangic " + String(start), Sim.new(suite.db, "", null, start))
	_measure("isleyen us", suite._busy("normal", 0))
	var big: Sim = suite._busy("normal", 0)
	for e in [["solar", 60], ["electrolyzer", 10], ["tank_water", 12], ["radiator", 18], ["tank_cryo", 3]]:
		for _i in e[1]:
			suite._put(big, [e[0]])
	big.credits = 100000000
	_measure("isleyen us, 130+ modul", big)
	_measure("us + 1 maden + 2 gemi", suite._fleet(1, 0))
	_measure("us + 2 maden + 3 gemi", suite._fleet(2, 0))
	quit()


func _measure(label: String, sim: Sim) -> void:
	var t0 := Time.get_ticks_usec()
	var done := sim.advance(WEEKS * 7 * Fixed.TICKS_PER_DAY)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("%-24s %6.1f ms/hafta  (%d gun kosuldu)" % [label, ms * 7 * Fixed.TICKS_PER_DAY / maxi(done, 1),
		done / Fixed.TICKS_PER_DAY])
