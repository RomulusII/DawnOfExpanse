extends TestCase
## ZORUNLU TEST 4 (docs/02, §5): data/ dosyalari semaya uyuyor ve tutarli.

func expected_stages() -> Array[String]:
	return ["icerik"]


func run() -> void:
	var loader := ContentLoader.new()
	var db := loader.load_all()

	eq(loader.errors.size(), 0, "icerik yuklemede hata: %s" % str(loader.errors))
	gte(db.process_order.size(), 5, "beklenen surec sayisi yuklenmedi")
	gte(db.resource_order.size(), 4, "beklenen kaynak sayisi yuklenmedi")

	for pid in ["water_launch", "solar_array", "electrolyzer", "propellant_depot", "o2_vent"]:
		check(db.get_process(pid) != null, "surec eksik: " + pid)

	eq(db.scenario.id, "vs_bootstrap", "senaryo id'si beklenenden farkli")
	eq(db.scenario.victory.resource, "propellant", "zafer kaynagi beklenenden farkli")
	gte(db.scenario.max_concurrent_builds, 1, "tersane kapasitesi en az 1 olmali")

	# Tampon kapasitesi bir cevrimin ciktisini alamiyorsa surec HIC calisamaz.
	# Sessiz kilitlenmenin en olasi kaynagi bu.
	for pid in db.process_order:
		var p := db.get_process(pid)
		for rid in p.outputs.keys():
			gte(p.cap_for(rid), int(p.outputs[rid]),
				"%s: '%s' tamponu bir cevrimin ciktisini alamiyor" % [pid, rid])
		for rid in p.inputs.keys():
			gte(p.cap_for(rid), int(p.inputs[rid]),
				"%s: '%s' tamponu bir cevrimin girdisini alamiyor" % [pid, rid])
	stage_done("icerik")
