extends SceneTree
## Arayuz ekran goruntusu araci.
##
##   godot --path . --script res://tools/screenshot.gd -- <cikti.png> [dolu] [tasarim] [don] [golge]
##
## Motorun kendi framebuffer'indan okur. "dolu": referans cozumun modullerini
## kurup uretime kadar isletir. "tasarim": tasarim moduna girip birkac taslak
## ekler/soker (yesil/kirmizi hayaletler). "don": kamerayi biraz dondurur.
## "golge": dolu kosuyu Dunya golgesindeki bir anda yakalar.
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


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_path = args[0]
	populate = args.has("dolu")
	design = args.has("tasarim")
	turn = args.has("don")
	args_golge = args.has("golge")

	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 3 and populate:
		# Referans cozumu kurup uretime kadar isletir: dolu bir istasyonun
		# ekranda nasil gorundugunu kontrol etmek icin.
		for entry in SliceSolution.build().actions:
			main.sim.apply_action(entry["action"])
		# 120. tick gunesli evre, 150. tick golge evresi.
		main.sim.run_ticks(150 if args_golge else 120)
	if frame == 4 and turn:
		main.view.yaw = 0.6
		main.view.dist = 120.0
		main.view._update_camera()
	if frame == 5 and design:
		main._enter_design()
		_draft_some()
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
