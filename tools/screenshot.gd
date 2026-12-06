extends SceneTree
## Arayuz ekran goruntusu araci.
##
##   godot --path . --script res://tools/screenshot.gd -- <cikti.png> [dolu] [tasarim] [don] [golge] [kizak] [menu] [anamenu] [harita] [kilit]
##
## Motorun kendi framebuffer'indan okur. "dolu": referans cozumun modullerini
## kurup uretime kadar isletir. "tasarim": tasarim moduna girip birkac taslak
## ekler/soker (yesil/kirmizi hayaletler). "don": kamerayi biraz dondurur.
## "golge": dolu kosuyu Dunya golgesindeki bir anda yakalar. "kizak": dolu usse
## kuzeyde bir insaat kizagi ekler ve bolgesi gorunsun diye kamerayi uzaklastirir.
## "menu": tasarim modunda paletin Enerji grubunun minik menusunu acik gosterir.
## "anamenu": ana menuyu acik birakir (yoksa kapatilir). Kayitlar okunmaz.
## "harita": Ay penceresi acikken haritayi acar ve Ay'i secer.
## "kilit": sigmayan su siparisiyle limani kilitler (iade dugmesi gorunur).
##
## --headless ile CALISMAZ: cizim olmadan yakalanacak bir kare de yoktur.
## Sunucuda: xvfb-run -a godot --rendering-driver opengl3 --path . --script ...

var main: Node
var frame := 0
var out_path := "ui.png"
var populate := false
var design := false
var turn := false
var args_golge := false
var slipway := false
var menu := false
var main_menu := false
var map := false
var lock := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_path = args[0]
	populate = args.has("dolu")
	design = args.has("tasarim")
	turn = args.has("don")
	args_golge = args.has("golge")
	slipway = args.has("kizak")
	menu = args.has("menu")
	main_menu = args.has("anamenu")
	map = args.has("harita")
	lock = args.has("kilit")

	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.persist = false    # oyuncunun kayitlarini ne okur ne yazar
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	# _ready ilk karede calisir; ana menu ondan once kapatilamaz.
	if frame == 1 and not main_menu:
		main._on_continue_pressed()
	if frame == 3 and populate:
		# Referans cozumu kurup uretime kadar isletir: dolu bir istasyonun
		# ekranda nasil gorundugunu kontrol etmek icin.
		for entry in SliceSolution.build().actions:
			main.sim.apply_action(entry["action"])
		if slipway:
			for a in [{ "type": "place", "x": 1, "y": -1, "module": "truss" },
					{ "type": "place", "x": 1, "y": -2, "module": "truss" },
					{ "type": "place", "x": 1, "y": -3, "module": "slipway" },
					{ "type": "commit" }]:
				if not main.sim.apply_action(a):
					print("kizak eylemi reddedildi: %s" % str(a))
		# 120. tick gunesli evre, 150. tick golge evresi.
		main.sim.run_ticks(150 if args_golge else 120)
	if frame == 4 and turn:
		main.view.yaw = 0.6
		main.view.dist = 120.0
		main.view._update_camera()
	if frame == 4 and slipway:
		main.view.dist = 300.0
		main.view.target = BaseView.cell_to_world(Vector2i(1, -8))
		main.view._update_camera()
	if frame == 5 and lock:
		main.sim.apply_action({ "type": "order", "supplier": "earth", "items": { "water": 100000 } })
		main.sim.run_ticks(main.content.get_supplier("earth").transit_ticks + 2)
	if frame == 5 and map:
		main.sim.tick = main.content.get_supplier("moon").opens_tick
		main._open_map()
		main._on_map_node("moon")
	if frame == 5 and design:
		main._enter_design()
		_draft_some()
	# Menu, palet dugmeleri yerlestikten sonra acilir (konumu onlara gore).
	if frame == 40 and design and menu:
		main._open_group_menu("energy")
	# Ilk kareler duzen hesaplanirken ve kamera tepeye donerken gecer.
	if frame < 60:
		return false

	var img := root.get_texture().get_image()
	if img == null:
		print("kare yakalanamadi")
		quit(1)
		return true
	var err := img.save_png(out_path)
	# Telefon butcesi icin kaba olcu: kare basina cizim cagrisi ve ucgen.
	print("cizim cagrisi: %d, ucgen: %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("kaydedildi: %s (%dx%d, hata=%d)" % [out_path, img.get_width(), img.get_height(), err])
	quit(0)
	return true


## Gosterim icin: bos bir hucreye panel ekle, bir uc modulu sok.
func _draft_some() -> void:
	var cells: Array = main._valid_cells()
	if not cells.is_empty():
		main._on_cell_tapped(cells[0])
	main._set_tool("radiator")
	cells = main._valid_cells()
	if not cells.is_empty():
		main._on_cell_tapped(cells[cells.size() - 1])
	main._set_tool("remove")
	for m in main.sim.modules:
		var d = main._draft.get_module(m.id)
		if d != null and main._draft.can_remove(m.id) and m.def_id != "control" and m.def_id != "docking":
			main._on_cell_tapped(Vector2i(m.x, m.y))
			break
	main._set_tool("solar")
