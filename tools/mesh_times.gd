extends SceneTree
## Ag (3B model) uretim sureleri (yerel): her modul, gemi parcasi ve yardimci
## agi sifirdan kurar, en agirdan hafife siralar.
##
##   godot --path . --script res://tools/mesh_times.gd
##
## Olcum ModuleArt.on_build'den: Kit'in kurulusundan commit'in sonuna. Ilkel
## govdelerin (kutu, silindir) ilk okunusu onu ilk isteyen aga yazilir; bu
## yuzden siralama alfabetik degil, oyundaki gibi tanim sirasiyla kurulur.
## Masaustu islemcisi + yerli kod, telefondaki WASM'dan cok hizlidir (kabaca
## 10-30 kat): mutlak degerler degil, aglarin BIRBIRINE ORANI anlamlidir.
## Telefondaki gercek sureler telemetride: perf_report.js "Ag uretimi".

var _rows: Array = []


func _initialize() -> void:
	var content: ContentDb = ContentLoader.new().load_all()
	ModuleArt.on_build = func(tag: String, ms: float) -> void: _rows.append([ms, tag])
	var t0 := Time.get_ticks_usec()
	ModuleArt.mat("hull")
	var mat_ms := (Time.get_ticks_usec() - t0) / 1000.0
	for id in content.module_order:
		var md: ContentDb.ModuleDef = content.modules[id]
		var art := md.base_id() + ("@big" if md.multicell else "")
		ModuleArt.mesh_for(art)
		if md.base_id() == "solar":
			ModuleArt.mesh_for(art + "@mast")
	ModuleArt.mesh_for("solar_wing")
	for p in [true, false]:
		ModuleArt.link_mesh(p)
		ModuleArt.link_joint_mesh(p)
		for x in [true, false]:
			ModuleArt.ship_link_mesh(p, x)
	for kind in ["cargo", "tanker"]:
		ModuleArt.ship_mesh(kind)
	for id in content.ship_part_order:
		var sp: ContentDb.ShipPart = content.ship_parts[id]
		ModuleArt.ship_part_mesh(id, sp.w, sp.h)
	for id in content.ship_order:
		var design: Array = []
		for e in content.get_ship(id).design:
			var sp: ContentDb.ShipPart = content.get_ship_part(String(e["p"]))
			if sp != null:
				design.append({ "p": sp.id, "x": int(e["x"]), "y": int(e["y"]), "w": sp.w, "h": sp.h })
		ModuleArt.ship_hull(design, "orange")
		ModuleArt.ship_shell_leaf_mesh(2.5, 10.0)
	ModuleArt.science_dish_mesh()
	ModuleArt.dig_cart_mesh()
	ModuleArt.dig_wheel_mesh()
	ModuleArt.dig_bucket_mesh()
	ModuleArt.dig_arm_mesh(4.5)
	ModuleArt.dig_arm_mesh(3.6, true)
	ModuleArt.mini_robot_mesh()
	ModuleArt.astronaut_mesh()
	ModuleArt.on_build = Callable()
	_rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var sum := 0.0
	for r in _rows:
		sum += r[0]
	print("malzemeler (dokular dahil): %.2f ms" % mat_ms)
	print("%d ag, toplam %.1f ms, en agir %.2f ms" % [_rows.size(), sum, _rows[0][0] if _rows.size() > 0 else 0.0])
	for r in _rows:
		print("  %7.2f ms  %5.1f%%  %s" % [r[0], 100.0 * r[0] / maxf(sum, 0.001), r[1]])
	quit()
