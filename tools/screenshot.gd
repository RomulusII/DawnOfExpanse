extends SceneTree
## Arayuz ekran goruntusu araci.
##
##   godot --path . --script res://tools/screenshot.gd -- <cikti.png> [dolu]
##
## Motorun kendi framebuffer'indan okur; masaustunde baska pencereler ustune
## binse bile goruntu temiz cikar. "dolu" argumani verilirse referans cozumun
## dugumlerini kurar, boylece dolu bir grafin nasil gorundugu de kontrol edilebilir.
##
## --headless ile CALISMAZ: cizim olmadan yakalanacak bir kare de yoktur.

var main: Control
var frame := 0
var out_path := "ui.png"
var populate := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_path = args[0]
	populate = args.size() > 1 and args[1] == "dolu"

	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 3 and populate:
		# Referans cozumu kurup uretime kadar isletir: dolu bir istasyonun
		# ekranda nasil gorundugunu kontrol etmek icin.
		for entry in SliceSolution.build().actions:
			main.sim.apply_action(entry["action"])
		main.sim.run_ticks(150)
		main._rebuild_station()
	# Ilk kareler duzen hesaplanirken gecer; erken yakalamak yari cizilmis UI verir.
	if frame < 12:
		return false

	var img := root.get_texture().get_image()
	if img == null:
		print("kare yakalanamadi")
		quit(1)
		return true
	var err := img.save_png(out_path)
	print("kaydedildi: %s (%dx%d, hata=%d)" % [out_path, img.get_width(), img.get_height(), err])
	quit(0)
	return true
