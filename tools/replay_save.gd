extends SceneTree
## Telemetriden cikan oyun kaydini kosar: gun basina ms, karar sayisi, nedenleri.
##
##   godot --headless --path . --script res://tools/replay_save.gd -- <kayit.json> [gun]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("kullanim: -- <kayit.json> [gun]")
		quit(1)
		return
	var content := ContentLoader.new().load_all()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var sim := Sim.from_dict(content, (data as Dictionary).get("state", {})) if data is Dictionary else null
	if sim == null:
		print("kayit kurulamadi")
		quit(1)
		return
	for d in (int(args[1]) if args.size() > 1 else 10):
		var n0 := sim.events_done()
		var u := Time.get_ticks_usec()
		sim.advance(Fixed.TICKS_PER_DAY)
		print("gun %d: %.0f ms, %d olay, %s" % [sim.tick / Fixed.TICKS_PER_DAY, (Time.get_ticks_usec() - u) / 1000.0,
			sim.events_done() - n0, sim.take_tally()])
	quit()
