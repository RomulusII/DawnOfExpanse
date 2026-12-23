extends SceneTree
## Bilgi penceresi yenilemesinin parcalarini olcer (ms, 20 tekrar ortalamasi):
##   godot --headless --path . --script res://tools/prof_info.gd
var main: Node
var frame := 0

func _initialize() -> void:
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.persist = false
	root.add_child(main)

func _t(c: Callable, n := 20) -> float:
	var t0 := Time.get_ticks_usec()
	for i in n:
		c.call()
	return (Time.get_ticks_usec() - t0) / 1000.0 / n

func _process(_d: float) -> bool:
	frame += 1
	if frame == 2:
		main._after_launch("easy")
	if frame < 5:
		return false
	main.sim.run_ticks(2000)
	for tab in main.INFO_TABS:
		main._open_info(tab)
		main._refresh_info()
		print("%-8s total %.2f  tiers %.2f  quick %.2f  page %.2f" % [tab, _t(main._refresh_info),
			_t(main._refresh_info_tiers), _t(main._refresh_quick), _t(_page.bind(tab))])
	print("refresh() whole %.2f" % _t(main._refresh))
	print("input_warning all rows %.2f  prod_page %.2f  store_views %.2f  energy %.2f" % [_t(_iw_all), _t(main._refresh_production_page), _t(main._refresh_store_views), _t(main._refresh_energy_page)])
	return true


func _page(tab: String) -> void:
	if tab == "kasa":
		main._refresh_cash()
	elif tab == "enerji":
		main._refresh_energy_page()
	elif tab == "yorunge":
		main._refresh_orbit_page()
	elif tab == "depo":
		main._refresh_store_page()
	else:
		main._refresh_production_page()
		main._refresh_store_views()


func _iw_all() -> void:
	for e in main._prod_rows:
		main._input_warning(String(e[1]))
