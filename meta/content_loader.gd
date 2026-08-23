class_name ContentLoader
extends RefCounted
## [4] JSON icerik dosyalarini okuyup ContentDb kurar.
##
## Dosya IO bilerek core/ disindadir: cekirdek katmani dosya sistemine ve
## JSON'a bagimsiz kalmalidir (docs/02, §2).

const DATA_DIR := "res://data/"

var errors: Array[String] = []


func load_all(data_dir: String = DATA_DIR) -> ContentDb:
	errors.clear()
	var db := ContentDb.new()

	var res_doc: Variant = _read_json(data_dir + "resources.json")
	var proc_doc: Variant = _read_json(data_dir + "processes.json")
	var scen_doc: Variant = _read_json(data_dir + "scenario.json")
	if res_doc == null or proc_doc == null or scen_doc == null:
		return db

	for entry in res_doc.get("resources", []):
		var r := ContentDb.ResourceDef.new()
		r.id = String(entry.get("id", ""))
		r.display_name = String(entry.get("display_name", r.id))
		r.unit = String(entry.get("unit", ""))
		r.scale = int(entry.get("scale", 1))
		if r.id == "":
			errors.append("resources.json: id'siz kayit")
			continue
		db.resources[r.id] = r
		db.resource_order.append(r.id)

	for entry in proc_doc.get("processes", []):
		var p := ContentDb.ProcessDef.new()
		p.id = String(entry.get("id", ""))
		p.display_name = String(entry.get("display_name", p.id))
		p.category = String(entry.get("category", "process"))
		p.inputs = _int_map(entry.get("inputs", {}))
		p.outputs = _int_map(entry.get("outputs", {}))
		p.energy_per_cycle = int(entry.get("energy_per_cycle", 0))
		p.energy_out_per_tick = int(entry.get("energy_out_per_tick", 0))
		p.cycle_ticks = int(entry.get("cycle_ticks", 1))
		p.build_ticks = int(entry.get("build_ticks", 0))
		p.default_buffer = int(entry.get("default_buffer", 0))
		p.buffer_cap = _int_map(entry.get("buffer_cap", {}))
		p.max_instances = int(entry.get("max_instances", -1))
		if p.id == "":
			errors.append("processes.json: id'siz kayit")
			continue
		db.processes[p.id] = p
		db.process_order.append(p.id)

	var s := ContentDb.Scenario.new()
	s.id = String(scen_doc.get("id", ""))
	s.display_name = String(scen_doc.get("display_name", s.id))
	s.seed_value = int(scen_doc.get("seed", 0))
	s.max_concurrent_builds = int(scen_doc.get("max_concurrent_builds", 1))
	var v_doc: Dictionary = scen_doc.get("victory", {})
	s.victory.resource = String(v_doc.get("resource", ""))
	s.victory.rate_per_hour = int(v_doc.get("rate_per_hour", 0))
	s.victory.sustain_ticks = int(v_doc.get("sustain_ticks", 0))
	db.scenario = s

	errors.append_array(db.validate())
	return db


## JSON sayilari kayan nokta olarak gelir; ic temsile girmeden once tamsayiya
## cevrilir. Bu donusum tek noktada tutulur (docs/02, §3.1).
func _int_map(raw: Variant) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for k in raw.keys():
			out[String(k)] = int(raw[k])
	return out


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("bulunamadi: " + path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		errors.append("gecersiz JSON: " + path)
		return null
	return parsed
