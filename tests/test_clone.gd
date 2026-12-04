extends TestCase
## Sim.clone(): tasarim modu taslaklari bu kopya uzerinde denenir.
##
## Iki sart var: (1) kopya ayni anda ayni parmak izini verir ve ayni eylem/tick
## dizisiyle ayni yolu izler; (2) kopyaya yapilan degisiklik asla gercek
## kosuya sizmaz. Ikincisi bozulursa iptal edilen taslak oyunu degistirir.


func expected_stages() -> Array[String]:
	return ["esit", "bagimsiz", "kimlik"]


func run() -> void:
	var db := ContentLoader.new().load_all()
	var sim := Sim.new(db)
	var rep := SliceSolution.build()
	for entry in rep.actions:
		sim.apply_action(entry["action"])
	sim.run_ticks(80)

	var copy := sim.clone()
	eq(copy.fingerprint(), sim.fingerprint(), "kopyanin parmak izi farkli")
	for _i in 60:
		sim.step()
		copy.step()
	eq(copy.fingerprint(), sim.fingerprint(), "kopya ile asil 60 tick sonra ayristi")
	stage_done("esit")

	# Kopyada yapilan takma / sokme asli degistirmemeli.
	var before := sim.fingerprint()
	var draft := sim.clone()
	var placed := false
	for m in draft.modules:
		for dir in draft.free_ports(m.id):
			if draft.apply_action({ "type": "attach", "parent": m.id, "dir": dir, "module": "truss" }):
				placed = true
				break
		if placed:
			break
	check(placed, "kopyada hicbir yere omurga takilamadi")
	draft.step()
	eq(sim.fingerprint(), before, "kopyadaki degisiklik asla sizdi")
	stage_done("bagimsiz")

	# Ayni eylem kopyada ve aslinda ayni modul kimligini uretmeli: kabulde
	# taslak eylemleri gercek kosuya aynen uygulanir.
	var a := sim.clone()
	var b := sim.clone()
	var action := {}
	for m in a.modules:
		var dirs := a.free_ports(m.id)
		if not dirs.is_empty():
			action = { "type": "attach", "parent": m.id, "dir": dirs[0], "module": "truss" }
			break
	check(a.apply_action(action), "kimlik denemesi icin takma basarisiz")
	check(b.apply_action(action), "ayni takma ikinci kopyada basarisiz")
	eq(a.modules.back().id, b.modules.back().id, "ayni eylem farkli kimlik uretti")
	stage_done("kimlik")
