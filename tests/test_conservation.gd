extends TestCase
## ZORUNLU TEST 3 (docs/02, §5): hicbir surec yoktan kaynak uretmiyor veya
## sessizce kaybetmiyor. Bilimsel gercekcilik iddiasinin sayisal karsiligi.
##
## Kaynak/yutak (source/sink) kategorileri bilerek muaftir: sevkiyat sisteme
## disaridan kutle sokar, tahliye disari atar. Donusum surecleri muaf DEGILDIR.

const MAX_TICKS := 400


func expected_stages() -> Array[String]:
	return ["kutle_dengesi", "negatif_tampon"]


func run() -> void:
	_test_recipe_mass_balance()
	_test_no_negative_buffers()


func _test_recipe_mass_balance() -> void:
	var db := ContentLoader.new().load_all()
	for pid in db.process_order:
		var p := db.get_process(pid)
		if p.category != "process":
			continue
		var in_mass := 0
		for rid in p.inputs.keys():
			in_mass += int(p.inputs[rid])
		var out_mass := 0
		for rid in p.outputs.keys():
			out_mass += int(p.outputs[rid])
		eq(out_mass, in_mass, "%s: kutle korunmuyor" % pid)
	stage_done("kutle_dengesi")


func _test_no_negative_buffers() -> void:
	var db := ContentLoader.new().load_all()
	var rep := SliceSolution.build()
	var sim := Sim.new(db)
	for entry in rep.actions:
		sim.apply_action(entry["action"])

	var violations := 0
	for _i in MAX_TICKS:
		sim.step()
		for n in sim.nodes:
			for rid in n.buf_in.keys():
				if int(n.buf_in[rid]) < 0:
					violations += 1
			for rid in n.buf_out.keys():
				if int(n.buf_out[rid]) < 0:
					violations += 1
		if sim.won:
			break
	eq(violations, 0, "negatif tampon tespit edildi (girdi kontrolu olmadan tuketim)")

	# Enerji de yoktan var edilemez: tuketim uretimi asamaz.
	lte(sim.energy_used, sim.energy_generated, "enerji tuketimi uretimi asti")
	stage_done("negatif_tampon")
