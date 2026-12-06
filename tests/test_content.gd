extends TestCase
## ZORUNLU TEST 4 (docs/02, §5): data/ dosyalari semaya uyuyor ve tutarli.

func expected_stages() -> Array[String]:
	return ["icerik"]


func run() -> void:
	var loader := ContentLoader.new()
	var db := loader.load_all()

	eq(loader.errors.size(), 0, "icerik yuklemede hata: %s" % str(loader.errors))
	gte(db.module_order.size(), 10, "beklenen modul sayisi yuklenmedi")
	gte(db.resource_order.size(), 4, "beklenen kaynak sayisi yuklenmedi")

	for mid in ["control", "truss", "docking", "solar", "battery", "radiator",
			"tank_water", "tank_gas", "tank_cryo", "electrolyzer",
			"propellant_plant", "o2_vent", "o2_transfer", "fuel_depot", "tug",
			"thruster", "assembler", "slipway"]:
		check(db.get_module(mid) != null, "modul eksik: " + mid)

	eq(db.scenario.id, "vs_safak", "senaryo id'si beklenenden farkli")
	eq(db.root_module_id(), "control", "kok modul 'control' olmali")
	check(db.get_resource(ContentDb.THRUST_RESOURCE) != null, "itici yakiti kaynaklarda yok")
	check(db.get_resource(FuelGoal.RESOURCE) != null, "yakit hedefinin kaynagi kaynaklarda yok")
	gte(db.scenario.base_build_slots, 1, "tersane kapasitesi en az 1 olmali")

	# Uretilen her kaynagi depolayabilen bir modul olmali; yoksa cevrim hicbir
	# zaman baslayamaz ve oyun sessizce kilitlenir.
	for mid in db.module_order:
		var m := db.get_module(mid)
		if not m.has_process():
			continue
		for rid in m.process.outputs.keys():
			check(db.has_storage_for(String(rid)),
				"%s '%s' uretiyor ama hicbir modul bunu depolayamiyor" % [mid, rid])

	# Tek bir cevrimin ciktisi istasyonun toplam kapasitesine sigmali.
	for mid in db.module_order:
		var m := db.get_module(mid)
		if not m.has_process():
			continue
		for rid in m.process.outputs.keys():
			var total := 0
			for other in db.module_order:
				total += int(db.get_module(other).storage.get(rid, 0))
			gte(total, int(m.process.outputs[rid]),
				"%s: '%s' icin toplam depo kapasitesi bir cevrimi bile alamiyor" % [mid, rid])

	# Yorunge dongusu tutarli olmali.
	gte(Fixed.ORBIT_TICKS, Fixed.ORBIT_SUNLIT_TICKS + 1,
		"yorungenin golge bolumu sifir olamaz")
	stage_done("icerik")
