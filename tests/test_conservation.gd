extends TestCase
## ZORUNLU TEST 3 (docs/02, §5): hicbir surec yoktan kaynak uretmiyor veya
## sessizce kaybetmiyor. Bilimsel gercekcilik iddiasinin sayisal karsiligi.
##
## Kaynak/yutak (logistics/sink) kategorileri bilerek muaftir: docking sisteme
## disaridan kutle sokar, tahliye disari atar. Donusum surecleri muaf DEGILDIR.

const MAX_TICKS := 1200


func expected_stages() -> Array[String]:
	return ["kutle_dengesi", "negatif_stok", "enerji_dengesi"]


func run() -> void:
	_test_recipe_mass_balance()
	_test_no_negative_store()
	_test_energy_balance()


func _test_recipe_mass_balance() -> void:
	var db := ContentLoader.new().load_all()
	for mid in db.module_order:
		var m := db.get_module(mid)
		if m.category != "process" or not m.has_process():
			continue
		var in_mass := 0
		for rid in m.process.inputs.keys():
			in_mass += int(m.process.inputs[rid])
		var out_mass := 0
		for rid in m.process.outputs.keys():
			out_mass += int(m.process.outputs[rid])
		eq(out_mass, in_mass, "%s: kutle korunmuyor" % mid)
	stage_done("kutle_dengesi")


func _test_no_negative_store() -> void:
	var sim := _run_reference()
	var violations := 0
	for rid in sim.store.keys():
		if int(sim.store[rid]) < 0:
			violations += 1
		if int(sim.store[rid]) > sim.capacity_of(String(rid)):
			violations += 1
	eq(violations, 0, "stok negatife dustu ya da kapasiteyi asti: %s" % str(sim.store))
	stage_done("negatif_stok")


func _test_energy_balance() -> void:
	var sim := _run_reference()
	# Enerji yoktan var edilemez: tuketim, uretim + bataryadan cekilebilecegi asamaz.
	lte(sim.power_used, sim.power_generated + sim.battery_capacity,
		"enerji tuketimi mumkun olan kaynagi asti")
	lte(sim.battery_charge, sim.battery_capacity, "batarya kapasitesinin uzerinde dolu")
	gte(sim.battery_charge, 0, "batarya sarji negatif")
	# Isi de oyle: atilan isi radyator kapasitesini asamaz.
	lte(sim.heat_generated, sim.heat_capacity, "atik isi radyator kapasitesini asti")
	stage_done("enerji_dengesi")


func _run_reference() -> Sim:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var goal := FuelGoal.new()
	for entry in SliceSolution.build().actions:
		sim.apply_action(entry["action"])
	for _i in MAX_TICKS:
		sim.step()
		goal.observe(sim)
		if goal.reached:
			break
	return sim
