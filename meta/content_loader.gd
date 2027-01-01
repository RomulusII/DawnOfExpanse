class_name ContentLoader
extends RefCounted
## [4] JSON icerik dosyalarini okuyup ContentDb kurar.
##
## Dosya IO bilerek core/ disindadir: cekirdek katmani dosya sistemine ve
## JSON'a bagimsiz kalmalidir (docs/02, §2).

const DATA_DIR := "res://data/"

var errors: Array[String] = []
## Okunan JSON dosyalarinin SHA-256 ozeti. Kayit ve replay buna baglanir: icerik
## (bir oran, bir maliyet) degisince ayni eylem listesi baska bir oyun olur.
var content_hash: String = ""
var _hashing := HashingContext.new()


func load_all(data_dir: String = DATA_DIR) -> ContentDb:
	errors.clear()
	var db := ContentDb.new()
	_hashing.start(HashingContext.HASH_SHA256)

	var res_doc: Variant = _read_json(data_dir + "resources.json")
	var mod_doc: Variant = _read_json(data_dir + "modules.json")
	var scen_doc: Variant = _read_json(data_dir + "scenario.json")
	var ship_doc: Variant = _read_json(data_dir + "ships.json")
	var sci_doc: Variant = _read_json(data_dir + "science.json")
	content_hash = _hashing.finish().hex_encode()
	if res_doc == null or mod_doc == null or scen_doc == null or ship_doc == null or sci_doc == null:
		return db
	_load_science(db, sci_doc)

	for entry in res_doc.get("resources", []):
		var r := ContentDb.ResourceDef.new()
		r.id = String(entry.get("id", ""))
		r.display_name = String(entry.get("display_name", r.id))
		r.unit = String(entry.get("unit", ""))
		r.scale = int(entry.get("scale", 1))
		r.payload = int(entry.get("payload", 0))
		r.launch_kg = int(entry.get("launch_kg", 0))
		r.cargo = String(entry.get("cargo", "solid"))
		r.local = bool(entry.get("local", false))
		if not ["liquid", "gas", "cryo", "solid"].has(r.cargo):
			errors.append("resources.json: %s tanimsiz kargo sinifi '%s'" % [r.id, r.cargo])
		if r.id == "":
			errors.append("resources.json: id'siz kayit")
			continue
		db.resources[r.id] = r
		db.resource_order.append(r.id)
		if bool(entry.get("is_block", false)):
			db.block_order.append(r.id)

	for entry in mod_doc.get("modules", []):
		var m := ContentDb.ModuleDef.new()
		m.id = String(entry.get("id", ""))
		m.display_name = String(entry.get("display_name", m.id))
		m.short_name = String(entry.get("short_name", m.display_name))
		m.category = String(entry.get("category", "core"))
		m.description = String(entry.get("description", ""))
		m.placement_class = String(entry.get("class", ""))
		m.pressurized = m.placement_class == "basincli"
		m.needs_free_side = bool(entry.get("needs_free_side", false))
		var zone: Dictionary = entry.get("build_zone", {})
		m.zone_width = int(zone.get("width", 0))
		m.zone_length = int(zone.get("length", 0))
		m.port_area = int(entry.get("port_area", 0))
		m.footprint = int(entry.get("footprint", 0))
		m.build_work = int(entry.get("build_work", 0))
		m.complex = String(entry.get("work_tier", "basit")) == "karmasik"
		m.maint_interval = int(entry.get("maint_interval", 0))
		m.maint_work = int(entry.get("maint_work", 0))
		m.robots = int(entry.get("robots", 0))
		m.robot_slots = int(entry.get("robot_slots", 0))
		m.observers = int(entry.get("observers", 0))
		m.researchers = int(entry.get("researchers", 0))
		m.crew_capacity = int(entry.get("crew_capacity", 0))
		var sreq: Dictionary = entry.get("site_requires", {})
		for site in sreq.keys():
			m.site_requires[String(site)] = String(sreq[site])
		m.max_instances = int(entry.get("max_instances", -1))
		m.is_root = bool(entry.get("is_root", false))
		m.starts_built = bool(entry.get("starts_built", false))
		m.cost = _int_map(entry.get("cost", {}))
		m.berths = int(entry.get("berths", 0))
		m.needs_berth = bool(entry.get("needs_berth", false))
		m.requires_module = String(entry.get("requires_module", ""))
		m.requires_anywhere = String(entry.get("requires_anywhere", ""))
		m.hide_locked = bool(entry.get("hide_locked", false))
		m.requires_license = String(entry.get("requires_license", ""))
		m.requires_research = String(entry.get("requires_research", ""))
		m.nea_research = String(entry.get("nea_research", ""))
		m.rd_core = bool(entry.get("rd_core", false))
		for f in entry.get("rd_addon", []):
			m.rd_addon.append(String(f))
		if entry.has("sites"):
			m.sites.clear()
			for site in entry["sites"]:
				m.sites.append(String(site))
		m.outpost_root = bool(entry.get("outpost_root", false))
		m.arm_only = bool(entry.get("arm_only", false))
		m.filler = bool(entry.get("filler", false))
		m.power_use = int(entry.get("power_use", 0))
		m.power_solar = int(entry.get("power_solar", 0))
		m.battery_capacity = int(entry.get("battery_capacity", 0))
		m.battery_rate = int(entry.get("battery_rate", 0))
		m.array_mw = int(entry.get("array_mw", 0))
		m.beam_mw = int(entry.get("beam_mw", 0))
		m.power_beam = int(entry.get("power_beam", 0))
		m.heat_out = int(entry.get("heat_out", 0))
		m.heat_reject = int(entry.get("heat_reject", 0))
		m.storage = _int_map(entry.get("storage", {}))
		m.drag_area = int(entry.get("drag_area", 0))
		m.mass = int(entry.get("mass", 0))
		m.thrust_propellant = int(entry.get("thrust_propellant", 0))
		m.thrust_altitude = int(entry.get("thrust_altitude", 0))
		if entry.has("process"):
			m.process = _process_from(entry["process"])
		if m.id == "":
			errors.append("modules.json: id'siz kayit")
			continue
		db.modules[m.id] = m
		db.module_order.append(m.id)
		if entry.has("sizes"):
			_add_size_tiers(db, m, String(entry["sizes"]), mod_doc.get("size_tiers", {}))

	var s := ContentDb.Scenario.new()
	s.id = String(scen_doc.get("id", ""))
	s.display_name = String(scen_doc.get("display_name", s.id))
	s.station_name = String(scen_doc.get("station_name", s.display_name))
	s.start_date = String(scen_doc.get("start_date", s.start_date))
	s.seed_value = int(scen_doc.get("seed", 0))
	s.start_credits = int(scen_doc.get("start_credits", 0))
	var credit: Dictionary = scen_doc.get("credit_line", {})
	s.credit_limit = int(credit.get("limit", 0))
	s.credit_annual_permille = int(credit.get("annual_rate_permille", 0))
	for entry in scen_doc.get("suppliers", []):
		var sup := ContentDb.SupplierDef.new()
		sup.id = String(entry.get("id", ""))
		sup.display_name = String(entry.get("display_name", sup.id))
		sup.transit_ticks = int(entry.get("transit_ticks", 0))
		sup.cargo_fee = int(entry.get("cargo_fee", 0))
		sup.altitude_priced = bool(entry.get("altitude_priced", false))
		sup.max_payload = int(entry.get("max_payload", 0))
		sup.needs_port = bool(entry.get("needs_port", false))
		sup.follows = String(entry.get("follows", ""))
		sup.prices = _int_map(entry.get("prices", {}))
		sup.delta_v = int(entry.get("delta_v", 0))
		var unlock: Dictionary = entry.get("unlock", {})
		sup.opens_tick = int(unlock.get("opens_tick", 0))
		sup.invest_credits = int(unlock.get("invest_credits", 0))
		sup.late_step_ticks = int(unlock.get("late_step_ticks", 0))
		sup.late_step_credits = int(unlock.get("late_step_credits", 0))
		if sup.id == "":
			errors.append("scenario.json: id'siz tedarikci")
			continue
		db.suppliers[sup.id] = sup
		db.supplier_order.append(sup.id)
	s.dock_ticks = int(scen_doc.get("dock_ticks", 40))
	s.capsule_dock_ticks = int(scen_doc.get("capsule_dock_ticks", s.dock_ticks))
	s.earth_transit_ticks = int(scen_doc.get("earth_transit_ticks", 30))
	var bd: Dictionary = scen_doc.get("buyer", {})
	s.buyer.transit_ticks = int(bd.get("transit_ticks", 60))
	s.buyer.load_ticks = int(bd.get("load_ticks", 120))
	s.buyer.capacity = int(bd.get("capacity", 0))
	s.buyer.min_value = int(bd.get("min_value", 0))
	s.buyer.recover_permille_per_hour = int(bd.get("recover_permille_per_hour", 0))
	s.buyer.prices = _int_map(bd.get("prices", {}))
	s.buyer.depth = _int_map(bd.get("depth", {}))
	for rid in bd.get("prices", {}).keys():
		s.buyer.order.append(String(rid))
	s.buyer.design = bd.get("design", [])
	var goals: Dictionary = scen_doc.get("goals", {})
	var goal_kg: Dictionary = goals.get("delivery_kg", {})
	for rid in goal_kg.keys():
		var gr := db.get_resource(String(rid))
		s.goal_delivery[String(rid)] = int(goal_kg[rid]) * (1 if gr == null else maxi(gr.scale, 1))
		s.goal_order.append(String(rid))
	s.goal_energy_gw = int(goals.get("energy_gw", 0))
	var en: Dictionary = scen_doc.get("energy", {})
	s.energy_price = int(en.get("price", 0))
	s.energy_floor = int(en.get("floor", 0))
	s.energy_half_mw = int(en.get("half_mw", 1))
	s.energy_eff = int(en.get("eff_permille", 1000))
	var wf: Dictionary = scen_doc.get("workforce", {})
	s.robot_rate = int(wf.get("robot_rate", 10))
	s.robot_complex_rate = int(wf.get("robot_complex_rate", 2))
	s.crew_rate = int(wf.get("crew_rate", 30))
	s.robot_cost = _int_map(wf.get("robot_cost", {}))
	s.crew_hire_credits = int(wf.get("crew_hire_credits", 0))
	s.crew_daily_credits = int(wf.get("crew_daily_credits", 0))
	s.crew_o2_per_hour = int(wf.get("crew_o2_per_hour", 0))
	s.crew_water_per_hour = int(wf.get("crew_water_per_hour", 0))
	s.start_altitude = int(scen_doc.get("start_altitude", 0))
	s.drag_factor_milli = int(scen_doc.get("drag_factor_milli", 0))
	s.base_drag = int(scen_doc.get("base_drag", 0))
	s.thrust_setpoint = int(scen_doc.get("thrust_setpoint", 0))
	var orbit: Dictionary = scen_doc.get("orbit", {})
	s.drag_ref_altitude = int(orbit.get("drag_ref_altitude", s.thrust_setpoint))
	s.scale_height = int(orbit.get("scale_height", 40000))
	s.shake_altitude = int(orbit.get("shake_altitude", 350000))
	s.critical_altitude = int(orbit.get("critical_altitude", 300000))
	s.deorbit_altitude = int(orbit.get("deorbit_altitude", 200000))
	s.setpoint_min = int(orbit.get("setpoint_min", s.thrust_setpoint))
	s.setpoint_max = int(orbit.get("setpoint_max", s.thrust_setpoint))
	s.setpoint_step = int(orbit.get("setpoint_step", 10000))
	s.price_permille_per_100km = int(orbit.get("price_permille_per_100km", 0))
	s.reference_mass = int(scen_doc.get("reference_mass", 0))
	for entry in scen_doc.get("starts", []):
		var st := ContentDb.StartDef.new()
		st.id = String(entry.get("id", ""))
		st.display_name = String(entry.get("name", st.id))
		st.description = String(entry.get("description", ""))
		st.summary = String(entry.get("summary", ""))
		st.store = _int_map(entry.get("store", {}))
		for rid in entry.get("fill", []):
			st.fill.append(String(rid))
		st.robots = int(entry.get("robots", 0))
		st.credits = int(entry.get("credits", 0))
		st.credit_limit = int(entry.get("credit_limit", 0))
		for e in entry.get("layout", []):
			st.layout.append({ "parent": int(e.get("parent", 0)), "dir": String(e.get("dir", "")),
				"module": String(e.get("module", "")) })
		if st.id == "" or s.starts.has(st.id):
			errors.append("scenario.json: id'siz ya da tekrar eden baslangic '%s'" % st.id)
			continue
		s.starts[st.id] = st
		s.start_order.append(st.id)
	s.base_start = String(scen_doc.get("base_start", s.start_order[0] if not s.start_order.is_empty() else ""))
	s.default_start = String(scen_doc.get("default_start", s.base_start))
	db.scenario = s
	for entry in scen_doc.get("licenses", []):
		var lic := ContentDb.LicenseDef.new()
		lic.id = String(entry.get("id", ""))
		lic.display_name = String(entry.get("name", lic.id))
		lic.description = String(entry.get("description", ""))
		lic.credits = int(entry.get("credits", 0))
		if lic.id == "":
			errors.append("scenario.json: id'siz lisans")
			continue
		db.licenses[lic.id] = lic
		db.license_order.append(lic.id)

	var nea_doc: Dictionary = scen_doc.get("nea", {})
	var nc := ContentDb.NeaConfig.new()
	nc.count = int(nea_doc.get("count", 0))
	nc.search_ticks = int(nea_doc.get("search_ticks", nc.search_ticks))
	nc.dv_min = _int_pair(nea_doc.get("dv_min", [0, 0]))
	nc.dv_span = _int_pair(nea_doc.get("dv_span", [0, 0]))
	nc.period = _int_pair(nea_doc.get("period", [60, 60]))
	nc.transit_eco = _int_pair(nea_doc.get("transit_eco", [1, 1]))
	nc.water_permille = _int_pair(nea_doc.get("water_permille", [0, 0]))
	nc.carbon_permille = _int_pair(nea_doc.get("carbon_permille", [0, 0]))
	nc.m_count = int(nea_doc.get("m_count", 0))
	nc.m_water_permille = _int_pair(nea_doc.get("m_water_permille", [0, 0]))
	nc.m_carbon_permille = _int_pair(nea_doc.get("m_carbon_permille", [0, 0]))
	nc.metal_permille = _int_pair(nea_doc.get("metal_permille", [0, 0]))
	nc.nickel_share_permille = _int_pair(nea_doc.get("nickel_share_permille", [100, 100]))
	nc.pgm_permille = _int_pair(nea_doc.get("pgm_permille", [0, 0]))
	nc.ree_permille = _int_pair(nea_doc.get("ree_permille", [0, 0]))
	nc.green_div = int(nea_doc.get("green_div", 5))
	nc.extra = int(nea_doc.get("extra", 0))
	nc.fast_dv_extra = int(nea_doc.get("fast_dv_extra", 0))
	nc.home_name = String(nea_doc.get("home_name", s.station_name))
	db.nea = nc
	# Guc ussu yerleri: asteroit adayi gibi bir hedef, ama sabit ve penceresi
	# hep acik (dv_span 0, yesil yari genislik = periyodun yarisi).
	for entry in scen_doc.get("power_sites", []):
		var pt := ContentDb.NeaTarget.new()
		pt.power = true
		pt.kind = "P"
		pt.id = String(entry.get("id", ""))
		pt.name = String(entry.get("name", pt.id))
		pt.sub = String(entry.get("sub", ""))
		pt.dv_min = int(entry.get("dv", 0))
		pt.dv_span = 0
		pt.period = Fixed.TICKS_PER_DAY
		pt.green_div = 1
		pt.transit_eco = int(entry.get("transit", 0))
		pt.fast_dv_extra = int(entry.get("fast_dv_extra", 0))
		pt.sun_permille = int(entry.get("sun_permille", 1000))
		pt.view_km = int(entry.get("view_km", 0))
		pt.root = String(entry.get("root", ""))
		pt.research = String(entry.get("research", ""))
		for le in entry.get("layout", []):
			if le is Dictionary:
				pt.layout.append({ "module": String(le.get("module", "")), "x": int(le.get("x", 0)), "y": int(le.get("y", 0)) })
		db.power_sites.append(pt)

	# Parcalar once: turlerin degerleri ilk surumlerinden turetilir.
	db.refit_work_permille = maxi(int(ship_doc.get("refit_work_permille", db.refit_work_permille)), 0)
	for entry in ship_doc.get("parts", []):
		var p := ContentDb.ShipPart.new()
		p.id = String(entry.get("id", ""))
		p.name = String(entry.get("name", p.id))
		p.short = String(entry.get("short", p.name))
		p.category = String(entry.get("category", "structure"))
		p.description = String(entry.get("description", ""))
		p.w = int(entry.get("w", 1))
		p.h = int(entry.get("h", 1))
		p.mass = int(entry.get("mass", 0))
		p.cost = _int_map(entry.get("cost", {}))
		p.build_work = int(entry.get("build_work", 0))
		p.fuel_capacity = int(entry.get("fuel_capacity", 0))
		p.cargo = _int_map(entry.get("cargo", {}))
		p.thrust_mass = int(entry.get("thrust_mass", 0))
		p.fuel = String(entry.get("fuel", ""))
		p.fuel_rate = int(entry.get("fuel_rate", 0))
		p.crew = int(entry.get("crew", 0))
		p.instrument = bool(entry.get("instrument", false))
		p.dock = bool(entry.get("dock", false))
		p.root = bool(entry.get("root", false))
		p.founds = String(entry.get("founds", ""))
		p.robots = int(entry.get("robots", 0))
		for le in entry.get("layout", []):
			if le is Dictionary:
				p.layout.append({ "module": String(le.get("module", "")), "x": int(le.get("x", 0)), "y": int(le.get("y", 0)) })
		p.power = int(entry.get("power", 0))
		p.power_use = int(entry.get("power_use", 0))
		p.battery = int(entry.get("battery", 0))
		p.heat_reject = int(entry.get("heat_reject", 0))
		p.requires_research = String(entry.get("requires_research", ""))
		p.requires_anywhere = String(entry.get("requires_anywhere", ""))
		if p.id == "":
			errors.append("ships.json: id'siz parca")
			continue
		db.ship_parts[p.id] = p
		db.ship_part_order.append(p.id)
	for entry in ship_doc.get("ships", []):
		var sh := ContentDb.ShipDef.new()
		sh.id = String(entry.get("id", ""))
		sh.display_name = String(entry.get("display_name", sh.id))
		sh.short_name = String(entry.get("short_name", sh.display_name))
		sh.description = String(entry.get("description", ""))
		sh.requires_anywhere = String(entry.get("requires_anywhere", ""))
		sh.requires_license = String(entry.get("requires_license", ""))
		sh.requires_research = String(entry.get("requires_research", ""))
		if sh.id == "":
			errors.append("ships.json: id'siz kayit")
			continue
		for ve in entry.get("variants", []):
			if not ve is Dictionary:
				continue
			var sv := ContentDb.ShipVariant.new()
			sv.id = String(ve.get("id", ""))
			sv.name = String(ve.get("name", sv.id))
			sv.title = String(ve.get("title", ""))
			sv.description = String(ve.get("description", ""))
			sv.requires_research = String(ve.get("requires_research", ""))
			sv.requires_anywhere = String(ve.get("requires_anywhere", ""))
			sv.design = ContentDb.canon_design(ve.get("design", []))
			sh.variants.append(sv)
		for oe in entry.get("options", []):
			if not oe is Dictionary:
				continue
			var so := ContentDb.ShipOption.new()
			so.id = String(oe.get("id", ""))
			so.name = String(oe.get("name", so.id))
			so.short = String(oe.get("short", ""))
			so.description = String(oe.get("description", ""))
			so.requires_research = String(oe.get("requires_research", ""))
			so.requires_anywhere = String(oe.get("requires_anywhere", ""))
			var sw: Variant = oe.get("swap", {})
			if sw is Dictionary:
				for k in (sw as Dictionary).keys():
					so.swap[String(k)] = String(sw[k])
			sh.options.append(so)
		db.ships[sh.id] = sh
		db.ship_order.append(sh.id)
		for c in db.variant_combos(sh.id):
			var vkey := ContentDb.design_key(db.option_design(sh.id, String(c[0]), c[1]))
			if not db._variant_keys.has(vkey):
				db._variant_keys[vkey] = [sh.id, String(c[0]), c[1]]
	# Turun degerleri = ilk surumunun degerleri (adi ve kilidi turun kendisi).
	for sid in db.ship_order:
		var sh: ContentDb.ShipDef = db.ships[sid]
		if sh.variants.is_empty():
			continue
		var v := db.design_def((sh.variants[0] as ContentDb.ShipVariant).design)
		for prop in ["build_work", "mass", "drag_area", "cost", "crew", "fuel", "fuel_capacity",
				"fuel_per_kms", "cargo_capacity", "cargo_caps", "founds", "layout", "robots", "instruments",
				"thrust_mass", "design", "cells", "power", "power_use", "battery", "heat_reject", "axis_offset"]:
			sh.set(prop, v.get(prop))
	# Tanimlar turlerin adiyla yeniden turetilsin (onbellek tur adindan once doldu).
	db._designs.clear()

	errors.append_array(db.validate())
	return db


## JSON sayilari kayan nokta olarak gelir; ic temsile girmeden once tamsayiya
## cevrilir. Bu donusum tek noktada tutulur (docs/02, §3.1).
## Boy basamaklari (docs/15): taban modulden Buyuk/Dev/Devasa surumleri turetir.
## Basamak k (2..): kapasite, guc, isi, surec x cap^(k-1); bedel, kutle, kurulum
## ve bakim isi x cost^(k-1); surukleme alani alanla (size^2) buyur. Kilit:
## basamagin bilim dugumu, ayrica tabaninin kilitleri (lisans, kilometre tasi).
## Bir alt basamagin kurulmus olmasi ARANMAZ (Akin, 2026-12-29: "cok kafa
## karistirici ve gereksiz"): Buyuk Ambar icin once kucuk ambar kurmak gerekmez.
func _add_size_tiers(db: ContentDb, base: ContentDb.ModuleDef, family: String, cfg: Dictionary) -> void:
	var fams: Dictionary = cfg.get("families", {})
	if not fams.has(family):
		errors.append("modules.json: %s tanimsiz boy ailesi '%s'" % [base.id, family])
		return
	var names: Array = cfg.get("names", ["", "Büyük", "Dev", "Devasa"])
	var cap_x := int(cfg.get("capacity_x", 10))
	var cost_x := int(cfg.get("cost_x", 7))
	var fam: Array = [base.id]
	var k := 1
	for t in fams[family]:
		k += 1
		var size := int(t.get("size", k))
		var f := int(pow(cap_x, k - 1))
		var c := int(pow(cost_x, k - 1))
		var m := ContentDb.ModuleDef.new()
		m.id = "%s_%d" % [base.id, k]
		m.tier = k
		m.size_base = base.id
		var pre: String = names[mini(k - 1, names.size() - 1)]
		m.display_name = "%s %s" % [pre, base.display_name]
		m.short_name = "%s %s" % [pre, base.short_name]
		m.description = "%s\n%s boy: %d×%d hücre · kapasite ×%d · bedel ×%d." % [base.description, pre, size, size, f, c]
		m.category = base.category
		m.placement_class = base.placement_class
		m.pressurized = base.pressurized
		m.needs_free_side = base.needs_free_side
		m.footprint = size
		m.multicell = base.footprint == 0
		m.build_work = base.build_work * c
		m.complex = base.complex
		m.maint_interval = base.maint_interval
		m.maint_work = base.maint_work * c
		m.robots = base.robots * f
		m.robot_slots = base.robot_slots * f
		m.crew_capacity = base.crew_capacity * f
		m.observers = base.observers * f
		m.researchers = base.researchers * f
		m.rd_core = base.rd_core
		m.rd_addon = base.rd_addon.duplicate()
		m.site_requires = base.site_requires.duplicate()
		m.max_instances = base.max_instances
		m.cost = _scaled(base.cost, c)
		m.berths = base.berths
		m.needs_berth = base.needs_berth
		m.requires_module = base.requires_module
		m.requires_anywhere = base.requires_anywhere
		m.requires_license = base.requires_license
		m.requires_research = String(t.get("research", ""))
		m.nea_research = base.nea_research
		m.sites = base.sites.duplicate()
		m.power_use = base.power_use * f
		m.power_solar = base.power_solar * f
		m.battery_capacity = base.battery_capacity * f
		m.battery_rate = base.battery_rate * f
		m.array_mw = base.array_mw * f
		m.beam_mw = base.beam_mw * f
		m.power_beam = base.power_beam * f
		m.heat_out = base.heat_out * f
		m.heat_reject = base.heat_reject * f
		m.storage = _scaled(base.storage, f)
		var side := maxi(base.footprint, 1)
		m.drag_area = base.drag_area * size * size / (side * side)
		m.mass = base.mass * c
		m.thrust_propellant = base.thrust_propellant * f
		m.thrust_altitude = base.thrust_altitude * f
		if base.process != null:
			m.process = _scaled_process(base.process, f)
		if m.requires_research != "" and not db.science_nodes.has(m.requires_research):
			errors.append("modules.json: %s tanimsiz bilim dugumu '%s'" % [m.id, m.requires_research])
		db.modules[m.id] = m
		db.module_order.append(m.id)
		fam.append(m.id)
	db.size_variants[base.id] = fam


## Surec tanimi; yedek (fallback) ve secenek (option) ayni bicimde ic ice.
func _process_from(p_doc: Dictionary) -> ContentDb.ProcessDef:
	var p := ContentDb.ProcessDef.new()
	p.inputs = _int_map(p_doc.get("inputs", {}))
	p.outputs = _int_map(p_doc.get("outputs", {}))
	p.cycle_ticks = int(p_doc.get("cycle_ticks", 1))
	p.energy_per_cycle = int(p_doc.get("energy_per_cycle", 0))
	p.heat_per_tick = int(p_doc.get("heat_per_tick", 0))
	p.credits_per_cycle = int(p_doc.get("credits_per_cycle", 0))
	p.reserve_permille = int(p_doc.get("reserve_permille", 0))
	p.refines = String(p_doc.get("refines", ""))
	for rid in p_doc.get("grade_outputs", []):
		p.grade_outputs.append(String(rid))
	for rid in p_doc.get("vent_outputs", []):
		p.vent_outputs.append(String(rid))
	if p_doc.has("fallback"):
		p.fallback = _process_from(p_doc["fallback"])
	if p_doc.has("option"):
		p.option = _process_from(p_doc["option"])
		p.option_name = String(p_doc.get("option_name", ""))
	return p


## Boy basamagi icin olceklenmis surec (cevrim suresi ayni, miktarlar x f).
func _scaled_process(bp: ContentDb.ProcessDef, f: int) -> ContentDb.ProcessDef:
	var p := ContentDb.ProcessDef.new()
	p.inputs = _scaled(bp.inputs, f)
	p.outputs = _scaled(bp.outputs, f)
	p.cycle_ticks = bp.cycle_ticks
	p.energy_per_cycle = bp.energy_per_cycle * f
	p.heat_per_tick = bp.heat_per_tick * f
	p.credits_per_cycle = bp.credits_per_cycle * f
	p.reserve_permille = bp.reserve_permille
	p.refines = bp.refines
	p.grade_outputs = bp.grade_outputs.duplicate()
	p.vent_outputs = bp.vent_outputs.duplicate()
	if bp.fallback != null:
		p.fallback = _scaled_process(bp.fallback, f)
	if bp.option != null:
		p.option = _scaled_process(bp.option, f)
		p.option_name = bp.option_name
	return p


func _scaled(src: Dictionary, x: int) -> Dictionary:
	var out := {}
	for key in src.keys():
		out[key] = int(src[key]) * x
	return out


func _int_map(raw: Variant) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for k in raw.keys():
			out[String(k)] = int(raw[k])
	return out


func _int_pair(raw: Variant) -> Array[int]:
	var out: Array[int] = []
	if raw is Array:
		for v in raw:
			out.append(int(v))
	return out


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("bulunamadi: " + path)
		return null
	var text := FileAccess.get_file_as_string(path)
	# Satir sonu farki (Windows checkout) ayni icerigi farkli ozetlemesin.
	_hashing.update(text.replace("\r", "").to_utf8_buffer())
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		errors.append("gecersiz JSON: " + path)
		return null
	return parsed


## Bilim icerigi (docs/14): dugumler, aletler, enstitu ve puan oranlari.
func _load_science(db: ContentDb, doc: Dictionary) -> void:
	var sc := ContentDb.ScienceConfig.new()
	var tiers: Array[int] = []
	for c in doc.get("tier_cost", [200, 600, 1500, 4000]):
		tiers.append(int(c))
	sc.tier_cost = tiers
	sc.repeat_growth = int(doc.get("repeat_growth_permille", 1500))
	var inst: Dictionary = doc.get("institute", {})
	sc.institute_found = int(inst.get("found_credits", 0))
	sc.credits_per_point = maxi(int(inst.get("credits_per_point", 10)), 1)
	for lv in inst.get("levels", []):
		sc.institute_levels.append({
			"max_budget": int(lv.get("max_budget", 0)),
			"upgrade_credits": int(lv.get("upgrade_credits", 0)),
			"upgrade_ticks": int(lv.get("upgrade_ticks", 0)),
		})
	var orbit: Dictionary = doc.get("orbit", {})
	sc.autonomy_per_hour = int(orbit.get("autonomy_per_hour", 0))
	sc.crew_per_hour = int(orbit.get("crew_per_hour", 0))
	sc.addon_bonus = int(orbit.get("addon_bonus_permille", 0))
	sc.fields = doc.get("fields", {})
	db.science = sc
	for entry in doc.get("anomalies", []):
		var a := ContentDb.AnomalyDef.new()
		a.id = String(entry.get("id", ""))
		a.name = String(entry.get("name", a.id))
		a.description = String(entry.get("description", ""))
		a.target_index = int(entry.get("target_index", 0))
		a.instrument = String(entry.get("instrument", ""))
		a.hours = int(entry.get("hours", 1))
		if a.id == "":
			errors.append("science.json: id'siz anomali")
			continue
		db.anomalies[a.id] = a
		db.anomaly_order.append(a.id)
	for entry in doc.get("nodes", []):
		var n := ContentDb.ScienceNode.new()
		n.id = String(entry.get("id", ""))
		n.name = String(entry.get("name", n.id))
		n.field = String(entry.get("field", ""))
		n.kind = String(entry.get("kind", "K"))
		n.tier = int(entry.get("tier", 1))
		n.levels = 0 if n.kind == "T" else int(entry.get("levels", 1))
		n.description = String(entry.get("description", ""))
		n.addon = String(entry.get("addon", ""))
		n.requires_anomaly = String(entry.get("requires_anomaly", ""))
		for r in entry.get("requires", []):
			n.requires.append({ "node": String(r.get("node", "")), "level": int(r.get("level", 1)) })
		for e in entry.get("effects", []):
			var ef := ContentDb.ScienceEffect.new()
			ef.kind = String(e.get("kind", ""))
			ef.target = String(e.get("target", "*"))
			ef.per_level = int(e.get("per_level", 0))
			ef.target_class = String(e.get("class", ""))
			n.effects.append(ef)
		if n.id == "":
			errors.append("science.json: id'siz dugum")
			continue
		db.science_nodes[n.id] = n
		db.science_order.append(n.id)
