extends SceneTree
## Gemi animasyonu kare dizisi: dolu usse su siparisi verir, gemi geldikten
## sonra animasyonu adim adim ilerletip her fazdan bir kare kaydeder.
##
##   godot --path . --script res://tools/ship_shots.gd -- <klasor> [uzak] [kargo]
##
## --headless ile CALISMAZ (cizim gerekir). "uzak": kamera geri cekilir,
## yaklasma yolunun tamami gorunur. "kargo": su tankeri yerine kuru yuk gemisi.

var main: Node
var frame := 0
var out_dir := "."
var far := false
## [gecen saniye, dosya adi]
const STOPS := [
	[3.0, "01-yaklasma"], [7.0, "02-yaklasma"], [10.8, "03-hizalama"],
	[14.5, "04-son-yaklasma"], [18.5, "05-temas"], [21.0, "06-kenetli"],
	[25.5, "07-ayrilma"], [28.5, "08-donus"], [31.5, "09-uzaklasma"],
]
var _stop := 0
var _elapsed := 0.0
## Yanasma oyun saatine bagli: kareler arasinda oyun saati de, yanasma
## STOPS'taki 19 saniyeye yayilacak hizla ilerletilir.
var _dock_start := 0.0
const APPROACH_SECONDS := 19.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	far = args.has("uzak")
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.persist = false
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 1:
		main._on_continue_pressed()
	if frame == 3:
		for entry in SliceSolution.build().actions:
			main.sim.apply_action(entry["action"])
		main.sim.run_ticks(120)
		# Referans cozum dokta sigmayan su birakir: iade et ki liman acilsin.
		var stuck = main.sim.stuck_order()
		while stuck != null:
			main.sim.apply_action({ "type": "return_order", "order": stuck.id })
			stuck = main.sim.stuck_order()
	if frame == 6:
		var items := { "struct": 1 } if OS.get_cmdline_user_args().has("kargo") else { "water": 5 }
		main.sim.apply_action({ "type": "order", "supplier": "earth", "items": items })
	if frame == 7:
		main.sim.run_ticks(main.content.get_supplier("earth").transit_ticks + 1)
	if frame == 8:
		var t: ShipTraffic = main.view._traffic
		print("gemi sayisi: %d, dok: %s, kuyruk: %s, dolu: %s" % [t.ship_count(), str(t._ports.keys()), str(t._queues), str(t._busy)])
		for o in main.sim.orders:
			print("  siparis %d durum %d kalan %d %s" % [o.id, o.state, o.remaining(), str(o.items)])
		var port: Transform3D = t._ports.values()[0]["xf"]
		for o in main.sim.orders:
			_dock_start = float(o.dock_tick)
		# Agiz cercevesinin -Z'si agzin disari baktigi yon (ust ya da alt).
		main.view.target = port.origin + port.basis * Vector3(0, 0, -8 if not far else -60)
		main.view.dist = 70.0 if not far else 420.0
		main.view.yaw = 0.9
		main.view._update_camera()
		t.time_scale = 0.0
	if frame < 30:
		return false
	# Kareler arasinda animasyonu elle ilerlet (gercek zaman beklemeden).
	if frame % 4 == 0 and _stop < STOPS.size():
		var t: ShipTraffic = main.view._traffic
		var goal: float = STOPS[_stop][0]
		while _elapsed < goal:
			var dt := minf(0.05, goal - _elapsed)
			_elapsed += dt
			_set_clock(_dock_start + minf(_elapsed, APPROACH_SECONDS + 1.0)
				* main.content.scenario.dock_ticks / APPROACH_SECONDS)
			t.time_scale = 1.0
			t._process(dt)
			t.time_scale = 0.0
		return false
	if frame % 4 == 2 and _stop < STOPS.size() and _elapsed >= STOPS[_stop][0]:
		var img := root.get_texture().get_image()
		var path := "%s/%s.png" % [out_dir, STOPS[_stop][1]]
		img.save_png(path)
		var t: ShipTraffic = main.view._traffic
		var s = t._ships[0] if t._ships.size() > 0 else null
		print("%s faz=%s t=%.1f" % [path, str(s.phase) if s else "-", s.t if s else 0.0])
		_stop += 1
	if _stop >= STOPS.size():
		quit(0)
		return true
	return false


## Duraklatilmis oyunun saatini verilen ana getirir: tam tick'lere kadar sim
## ilerler, kesir main'in duraklatma kesrine yazilir.
func _set_clock(at: float) -> void:
	while main.sim.tick < int(floor(at)):
		main.sim.step()
	main._held_fraction = at - floor(at)
	main.view.set_ship_clock(at, main.content.scenario.dock_ticks)
