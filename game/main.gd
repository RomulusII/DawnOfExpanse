extends Control
## [3] Sunum katmani — Safak Istasyonu gorunumu.
##
## Bu katman simulasyonun durumunu OKUR ve ona KOMUT gonderir; ic durumunu asla
## dogrudan yazmaz (docs/02, §2). Godot'a bagimli tek katman burasidir.
##
## Etkilesim: her modulun bos portlarinda bir "+" dugmesi belirir. Dugmeye
## basmak, o yone takilabilecek modullerin listesini acar. Kablo surukleme yok —
## fiziksel olarak bagli her modul zaten ortak hatti paylasir.

const TICK_RATES := [0, 2, 8]           ## duraklat / 1x / 4x  (tick / saniye)
const SPEED_LABELS := ["II", "1x", "4x"]
const REPLAY_PATH := "user://son_kosu.json"

## Mantiksal cozunurluk mobil hedefe gore 1080x1920 (project.godot). Godot bunu
## masaustu penceresine sigdirmak icin kuculttugunden, yazi boyutlari da mantiksal
## olcege gore verilmelidir — motorun 16px varsayilani burada okunmaz kalir.
const FONT_BASE := 30
const FONT_TITLE := 44
const FONT_GOAL := 34
const FONT_CELL := 24
const TOUCH_HEIGHT := 84

## Izgara olculeri (mantiksal piksel). Bosluk, port dugmesinin hucrelerin
## uzerine binmeden aralarina sigacagi kadar genis olmalidir.
const CELL := 250
const CELL_GAP := 60
const PORT_SIZE := 52
const CELL_BOX := CELL - CELL_GAP       ## hucrenin gorunen kenar uzunlugu
const MARGIN := 400                     ## izgaranin her yonde buyume payi
const MAX_CELL_LINES := 3               ## hucreye sigan azami durum satiri

var content: ContentDb
var sim: Sim
var replay: Replay

var _speed := 0
var _last_tick_msec := 0

var _canvas: Control
var _scroll: ScrollContainer
## Izgaranin sol-ust ucu. Istasyon negatif yone buyudugunde tuval koordinatlari
## negatife dusmesin diye tum hucreler bu noktaya gore konumlanir.
var _origin := Vector2i(0, 0)
var _cells: Dictionary = {}             ## modul id -> PanelContainer
var _cell_info: Dictionary = {}         ## modul id -> Label
var _port_buttons: Array[Button] = []
var _menu: PopupMenu
var _menu_options: Array[String] = []
var _pending_parent := 0
var _pending_dir := ""
var _cell_menu: PopupMenu
var _cell_menu_options: Array[String] = []
var _pending_module := 0

var _title: Label
var _goal: Label
var _status: Label
var _power: Label
var _speed_button: Button
var _credits: Label
var _bill: Label
var _orders_label: Label
var _commit_button: Button
var _order_button: Button
var _water_button: Button
var _fuel_button: Button
var _fabricate_button: Button
var _layout_dirty := true
var _centered := false


func _ready() -> void:
	var loader := ContentLoader.new()
	content = loader.load_all()
	if not loader.errors.is_empty():
		push_error("Icerik yuklenemedi: %s" % str(loader.errors))
	_new_run()
	_build_ui()
	_rebuild_station()
	_refresh()


func _new_run() -> void:
	sim = Sim.new(content)
	replay = Replay.new()
	replay.scenario_id = content.scenario.id
	replay.seed_value = content.scenario.seed_value
	_speed = 0
	_last_tick_msec = 0


# --------------------------------------------------------------------- UI ---

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _make_theme()

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# --- ust bilgi seridi
	var header := PanelContainer.new()
	root.add_child(header)
	var header_pad := MarginContainer.new()
	_pad(header_pad, 20, 12)
	header.add_child(header_pad)
	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 6)
	header_pad.add_child(header_box)

	_title = Label.new()
	_title.text = content.scenario.station_name
	_title.add_theme_font_size_override("font_size", FONT_TITLE)
	header_box.add_child(_title)

	_goal = Label.new()
	_goal.add_theme_font_size_override("font_size", FONT_GOAL)
	header_box.add_child(_goal)

	_power = Label.new()
	header_box.add_child(_power)

	_status = Label.new()
	_status.add_theme_color_override("font_color", Color(0.62, 0.68, 0.76))
	header_box.add_child(_status)

	# --- istasyon tuvali (kaydirilabilir)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_scroll)

	_canvas = Control.new()
	_canvas.custom_minimum_size = Vector2(MARGIN * 2, MARGIN * 2)
	_scroll.add_child(_canvas)

	_menu = PopupMenu.new()
	_menu.id_pressed.connect(_on_menu_selected)
	add_child(_menu)

	_cell_menu = PopupMenu.new()
	_cell_menu.id_pressed.connect(_on_cell_menu_selected)
	add_child(_cell_menu)

	# --- tedarik paneli
	#
	# Tasarim bedava, insaat pahali. Oyuncu once tasarlar, sonra "Insa Et" der;
	# fatura burada cikar ve malzeme ya siparis edilir ya yerinde uretilir.
	var supply := PanelContainer.new()
	root.add_child(supply)
	var supply_pad := MarginContainer.new()
	_pad(supply_pad, 20, 10)
	supply.add_child(supply_pad)
	var supply_box := VBoxContainer.new()
	supply_box.add_theme_constant_override("separation", 6)
	supply_pad.add_child(supply_box)

	_credits = Label.new()
	_credits.add_theme_font_size_override("font_size", FONT_GOAL)
	supply_box.add_child(_credits)

	_bill = Label.new()
	_bill.add_theme_color_override("font_color", Color(0.62, 0.68, 0.76))
	supply_box.add_child(_bill)

	var supply_row := HBoxContainer.new()
	supply_row.add_theme_constant_override("separation", 10)
	supply_box.add_child(supply_row)

	_commit_button = Button.new()
	_commit_button.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	_commit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_commit_button.tooltip_text = "Tasarımı onayla: modüller malzeme kuyruğuna girer."
	_commit_button.pressed.connect(_on_commit_pressed)
	supply_row.add_child(_commit_button)

	_order_button = Button.new()
	_order_button.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	_order_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_order_button.pressed.connect(_on_order_pressed)
	supply_row.add_child(_order_button)

	var supply_row2 := HBoxContainer.new()
	supply_row2.add_theme_constant_override("separation", 10)
	supply_box.add_child(supply_row2)

	_water_button = Button.new()
	_water_button.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	_water_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_water_button.pressed.connect(_on_water_pressed)
	supply_row2.add_child(_water_button)

	_fabricate_button = Button.new()
	_fabricate_button.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	_fabricate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fabricate_button.text = "Otomatik Üret"
	_fabricate_button.disabled = true
	# Yerinde uretim 2. seviye metal zincirine baglidir; bu fazda yoktur.
	# Dugmeyi gizlemek yerine sebebiyle gostermek oyunun yayini anlatir.
	_fabricate_button.tooltip_text = "Yerinde üretim için rafineri gerekir — 2. seviye metal zinciri henüz yok."
	supply_row2.add_child(_fabricate_button)

	# Hazir yakit: pahali ama aninda. Elektroliz zinciri kurmanin alternatifi.
	_fuel_button = Button.new()
	_fuel_button.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	_fuel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fuel_button.pressed.connect(_on_fuel_pressed)
	supply_box.add_child(_fuel_button)

	_orders_label = Label.new()
	_orders_label.add_theme_color_override("font_color", Color(0.62, 0.68, 0.76))
	supply_box.add_child(_orders_label)

	# --- alt kontrol seridi
	var footer := PanelContainer.new()
	root.add_child(footer)
	var footer_pad := MarginContainer.new()
	_pad(footer_pad, 20, 12)
	footer.add_child(footer_pad)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 10)
	footer_pad.add_child(controls)

	_speed_button = Button.new()
	_speed_button.custom_minimum_size = Vector2(130, TOUCH_HEIGHT)
	_speed_button.tooltip_text = "Duraklat / 1x / 4x"
	_speed_button.pressed.connect(_on_speed_pressed)
	controls.add_child(_speed_button)

	var reset := Button.new()
	reset.text = "Yeniden başla"
	reset.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.pressed.connect(_on_reset_pressed)
	controls.add_child(reset)

	var save := Button.new()
	save.text = "Kaydı dışa aktar"
	save.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.tooltip_text = "Koşuyu replay olarak yazar: " + REPLAY_PATH
	save.pressed.connect(_on_save_pressed)
	controls.add_child(save)


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_BASE
	return t


func _pad(m: MarginContainer, h: int, v: int) -> void:
	m.add_theme_constant_override("margin_left", h)
	m.add_theme_constant_override("margin_right", h)
	m.add_theme_constant_override("margin_top", v)
	m.add_theme_constant_override("margin_bottom", v)


func _process(_delta: float) -> void:
	# Simulasyon delta ALMAZ. Gercek zaman yalnizca burada, kac tick'in
	# isletilecegine karar vermek icin kullanilir (docs/02, §3.3).
	var rate: int = TICK_RATES[_speed]
	if rate > 0 and not sim.won:
		var now := Time.get_ticks_msec()
		var interval := 1000 / rate
		if _last_tick_msec == 0:
			_last_tick_msec = now
		var guard := 0
		while now - _last_tick_msec >= interval and guard < 64:
			_last_tick_msec += interval
			guard += 1
			sim.step()
			if sim.won:
				break
	if _layout_dirty:
		_rebuild_station()
	_refresh()


# ---------------------------------------------------------------- eylemler ---

## Tek giris noktasi: her oyuncu eylemi hem simulasyona hem replay'e gider.
## Kayit ile oynanan kosunun ayrisamamasi bu tekillige bagli.
func _do(action: Dictionary) -> bool:
	var at_tick := sim.tick
	if not sim.apply_action(action):
		return false
	replay.record(at_tick, action)
	_layout_dirty = true
	return true


func _on_port_pressed(parent_id: int, dir: String) -> void:
	_pending_parent = parent_id
	_pending_dir = dir
	_menu.clear()
	_menu_options.clear()
	for mid in content.module_order:
		var d := content.get_module(mid)
		if d.is_root:
			continue
		if d.max_instances >= 0 and sim.instance_count(mid) >= d.max_instances:
			continue
		if not sim.can_attach(parent_id, dir, mid):
			continue
		var label := "%s   %d port · %d tick" % [d.display_name, d.port_count, d.build_ticks]
		_menu.add_item(label, _menu_options.size())
		_menu_options.append(mid)
	if _menu_options.is_empty():
		return
	_menu.reset_size()
	_menu.position = Vector2i(get_viewport().get_mouse_position())
	_menu.popup()


func _on_menu_selected(index: int) -> void:
	if index < 0 or index >= _menu_options.size():
		return
	_do({ "type": "attach", "parent": _pending_parent, "dir": _pending_dir,
		"module": _menu_options[index] })


## Modul menusu. Dogrudan sokmek tehlikeliydi: tek yanlis dokunus modulu
## goturuyordu. Ayrica akiskan bosaltma dugmesinin de bir yeri olmali.
func _on_cell_pressed(module_id: int) -> void:
	_pending_module = module_id
	_cell_menu.clear()
	_cell_menu_options.clear()

	var fluids := sim.purgeable(module_id)
	if not fluids.is_empty():
		var names: Array[String] = []
		for rid in fluids:
			names.append("%s %s" % [_res_name(rid), _fmt(sim.amount_of(rid), rid)])
		_cell_menu.add_item("Boşalt — %s" % ", ".join(names), _cell_menu_options.size())
		_cell_menu_options.append("purge")

	_cell_menu.add_item("Söküp kaldır", _cell_menu_options.size())
	_cell_menu_options.append("remove")

	_cell_menu.reset_size()
	_cell_menu.position = Vector2i(get_viewport().get_mouse_position())
	_cell_menu.popup()


func _on_cell_menu_selected(index: int) -> void:
	if index < 0 or index >= _cell_menu_options.size():
		return
	match _cell_menu_options[index]:
		"purge":
			_do({ "type": "purge", "module": _pending_module })
		"remove":
			# Uc modulunu sokmek: yalnizca uzerinde baska modul yoksa.
			_do({ "type": "remove", "module": _pending_module })


func _on_commit_pressed() -> void:
	_do({ "type": "commit" })


func _on_order_pressed() -> void:
	var items := _plan_block_order()
	if items.is_empty():
		return
	_do({ "type": "order", "supplier": _supplier_id(), "items": items })


func _on_water_pressed() -> void:
	var items := _plan_water_order()
	if items.is_empty():
		return
	_do({ "type": "order", "supplier": _supplier_id(), "items": items })


func _on_fuel_pressed() -> void:
	var items := _plan_fuel_order()
	if items.is_empty():
		return
	_do({ "type": "order", "supplier": _supplier_id(), "items": items })


func _supplier_id() -> String:
	# Bu fazda tek tedarikci var. Ay acildiginda burasi bir secime doner
	# (konsept dokumu §8: tarih pencereyi acar, yatirim kapidan gecirir).
	return content.supplier_order[0] if not content.supplier_order.is_empty() else ""


## Eksik malzemeyi ismarlanabilir bir sevkiyata cevirir.
##
## Iki tavana birden uyar: DEPO bosluguna ve ROKET kapasitesine. Oyuncuyu
## sigmayacak bir siparise birakmak, en bastaki elektroliz sasikinliginin
## aynisini uretirdi — kargo dokta kilitli kalir ve sebebi gorunmez.
func _plan_block_order() -> Dictionary:
	var s := content.get_supplier(_supplier_id())
	if s == null:
		return {}
	var want := sim.shortfall()
	var items := {}
	for rid in content.block_order:
		var need := int(want.get(rid, 0))
		if need <= 0:
			continue
		var take := mini(need, _free_space(rid))
		if take > 0:
			items[rid] = take
	return _fit_payload(items, s)


func _plan_water_order() -> Dictionary:
	var s := content.get_supplier(_supplier_id())
	if s == null or not s.sells("water"):
		return {}
	var take := _free_space("water")
	if take <= 0:
		return {}
	return _fit_payload({ "water": take }, s)


## Dunya'dan hazir yakit. Kilogrami sudan pahali VE kargo hacmi uc kat: sivi
## hidrojen seyrektir, roketin hacmini yer. Elektroliz zinciri kurmak bu yuzden
## bir yatirimdir — marjinal maliyeti dusurur, ama once sermaye ister.
func _plan_fuel_order() -> Dictionary:
	var s := content.get_supplier(_supplier_id())
	if s == null or not s.sells("propellant"):
		return {}
	var take := _free_space("propellant")
	if take <= 0:
		return {}
	return _fit_payload({ "propellant": take }, s)


## Depoda su an bos olan yer: kapasite - stok - yoldaki siparisler.
func _free_space(rid: String) -> int:
	var incoming := 0
	for o in sim.orders:
		incoming += int(o.items.get(rid, 0))
	return maxi(sim.capacity_of(rid) - sim.amount_of(rid) - incoming, 0)


## Sevkiyati roketin tasima kapasitesine sigdirir: once orantili kucultur,
## sonra artan hacmi sirayla doldurur.
func _fit_payload(items: Dictionary, s: ContentDb.SupplierDef) -> Dictionary:
	if s.max_payload <= 0:
		return items
	var total := content.order_payload(items)
	if total <= s.max_payload:
		return items

	var scaled := {}
	for rid in items.keys():
		scaled[rid] = int(items[rid]) * s.max_payload / total
	# Orantili kuculttukten sonra kalan bosluk sirayla doldurulur; boylece
	# tabana yuvarlamadan dogan kayip geri kazanilir.
	for rid in content.block_order + ["water"]:
		if not scaled.has(rid):
			continue
		var r := content.get_resource(rid)
		if r == null or r.payload <= 0:
			continue
		var room := s.max_payload - content.order_payload(scaled)
		var step := maxi(r.scale / maxi(r.payload, 1), 1)
		while room > 0 and int(scaled[rid]) + step <= int(items[rid]):
			scaled[rid] = int(scaled[rid]) + step
			if content.order_payload(scaled) > s.max_payload:
				scaled[rid] = int(scaled[rid]) - step
				break
			room = s.max_payload - content.order_payload(scaled)
	var out := {}
	for rid in scaled.keys():
		if int(scaled[rid]) > 0:
			out[rid] = int(scaled[rid])
	return out


func _on_speed_pressed() -> void:
	_speed = (_speed + 1) % TICK_RATES.size()
	_last_tick_msec = Time.get_ticks_msec()


func _on_reset_pressed() -> void:
	_new_run()
	_layout_dirty = true


func _on_save_pressed() -> void:
	replay.save_to(REPLAY_PATH)


# ----------------------------------------------------------------- gorunum ---

## Izgarayi bastan kurar. Modul sayisi ~25 civarinda oldugu icin tam yeniden
## kurma yeterince ucuz; artimli guncelleme karmasikligina gerek yok.
func _rebuild_station() -> void:
	_layout_dirty = false

	# Izgara sola/yukari buyuduyse tum hucreler saga/asagi kayar. Kaydirmayi ayni
	# miktarda telafi et, aksi halde modul ekleyince gorunum yerinden sicrar.
	var b := _grid_bounds()
	var shift := Vector2i(_origin.x - b.x, _origin.y - b.y)
	_origin = Vector2i(b.x, b.y)
	if shift != Vector2i.ZERO:
		_scroll.scroll_horizontal += shift.x * CELL
		_scroll.scroll_vertical += shift.y * CELL

	for child in _canvas.get_children():
		child.queue_free()
	_cells.clear()
	_cell_info.clear()
	_port_buttons.clear()

	for m in sim.modules:
		var d := content.get_module(m.def_id)
		var cell := PanelContainer.new()
		cell.position = _cell_pos(m.x, m.y)
		cell.custom_minimum_size = Vector2(CELL_BOX, CELL_BOX)
		cell.size = cell.custom_minimum_size
		# Tasan metin komsu hucrelerin ve port dugmelerinin uzerine binmesin.
		cell.clip_contents = true
		cell.tooltip_text = _module_tooltip(d)
		_canvas.add_child(cell)

		var pad := MarginContainer.new()
		_pad(pad, 10, 8)
		cell.add_child(pad)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		pad.add_child(box)

		var name_label := Label.new()
		name_label.text = d.short_name
		name_label.add_theme_font_size_override("font_size", FONT_CELL + 2)
		name_label.add_theme_color_override("font_color", _category_color(d.category))
		box.add_child(name_label)

		var info := Label.new()
		info.add_theme_font_size_override("font_size", FONT_CELL)
		box.add_child(info)
		_cells[m.id] = cell
		_cell_info[m.id] = info

	# Port dugmeleri TUM hucrelerden sonra eklenir: aksi halde sonra gelen bir
	# hucre, onceki modulun dugmelerinin ustunu kapatir.
	for m in sim.modules:
		for dir in sim.free_ports(m.id):
			_add_port_button(m, dir)

	_canvas.custom_minimum_size = _canvas_size()
	if not _centered:
		_centered = true
		call_deferred("_center_view")


## Kok modul merkezde durur ama tuval MARGIN kadar kaydiriktir; acilista
## gorunumu istasyonun uzerine getir.
func _center_view() -> void:
	var target := _cell_pos(0, 0) + Vector2(CELL_BOX, CELL_BOX) / 2.0
	_scroll.scroll_horizontal = int(target.x - _scroll.size.x / 2.0)
	_scroll.scroll_vertical = int(target.y - _scroll.size.y / 2.0)


func _add_port_button(m: Sim.StationModule, dir: String) -> void:
	var b := Button.new()
	b.text = "+"
	b.custom_minimum_size = Vector2(PORT_SIZE, PORT_SIZE)
	b.size = b.custom_minimum_size
	b.tooltip_text = "Bu porta modül tak"
	var base := _cell_pos(m.x, m.y)
	var half := CELL_BOX / 2.0
	var offset := Vector2(half - PORT_SIZE / 2.0, half - PORT_SIZE / 2.0)
	offset.x += Fixed.dir_delta_x(dir) * (half + CELL_GAP / 2.0)
	offset.y += Fixed.dir_delta_y(dir) * (half + CELL_GAP / 2.0)
	b.position = base + offset
	b.pressed.connect(_on_port_pressed.bind(m.id, dir))
	_canvas.add_child(b)
	_port_buttons.append(b)


## Izgara koordinatini tuval konumuna cevirir. Konum _origin'e GOREdir: aksi
## halde negatif koordinatli moduller tuvalin disina duser ve kaydirilarak
## ulasilamaz. MARGIN, en distaki modulun otesinde birakilan paydir.
func _cell_pos(x: int, y: int) -> Vector2:
	return Vector2(
		MARGIN + (x - _origin.x) * CELL,
		MARGIN + (y - _origin.y) * CELL)


## Izgaranin sinirlarini dondurur: (min_x, min_y, max_x, max_y).
func _grid_bounds() -> Vector4i:
	var b := Vector4i(0, 0, 0, 0)
	for m in sim.modules:
		b.x = mini(b.x, m.x)
		b.y = mini(b.y, m.y)
		b.z = maxi(b.z, m.x)
		b.w = maxi(b.w, m.y)
	return b


func _canvas_size() -> Vector2:
	var b := _grid_bounds()
	return Vector2(
		MARGIN * 2 + (b.z - b.x + 1) * CELL,
		MARGIN * 2 + (b.w - b.y + 1) * CELL)


func _refresh() -> void:
	var v := content.scenario.victory

	if sim.won:
		_goal.text = "TAMAMLANDI — skor: %d tick" % sim.win_tick
	else:
		_goal.text = "%s  %s / %s saatte   ·   sürdürme %d/%d" % [
			_res_name(v.resource),
			_fmt(sim.current_rate_per_hour(), v.resource),
			_fmt(v.rate_per_hour, v.resource),
			sim.sustain_progress(), v.sustain_ticks]

	var battery_pct := 0
	if sim.battery_capacity > 0:
		battery_pct = sim.battery_charge * 100 / sim.battery_capacity
	_power.text = "güç %d/%d Wh   ·   batarya %d%%   ·   ısı %d/%d" % [
		sim.power_used, sim.power_generated, battery_pct,
		sim.heat_generated, sim.heat_capacity]

	# Toplam gostergeler saglikli gorunurken de uretim durabilir: duran surec
	# kendi isisini/yukunu uretmedigi icin bütçe bol gorunur. Durma sebeplerini
	# ayrica ozetlemek sart.
	var flags: Array[String] = []
	if sim.brownout:
		flags.append("KARARTMA")
	if sim.overheat:
		flags.append("AŞIRI ISINMA")
	if sim.power_limited:
		flags.append("ENERJİ YETERSİZ")
	if sim.heat_limited:
		flags.append("RADYATÖR YETERSİZ")
	var stalled := 0
	for m in sim.modules:
		if m.state == Sim.ModuleState.STALLED:
			stalled += 1
	if stalled > 0:
		flags.append("%d modül durdu" % stalled)
	var orbit := "güneşte" if sim.sunlit else "GÖLGEDE"
	_status.text = "tick %d   ·   %s (%d)   ·   irtifa %d km   ·   %s%s" % [
		sim.tick, orbit, sim.ticks_to_orbit_change(),
		sim.altitude / 1000, SPEED_LABELS[_speed],
		"" if flags.is_empty() else "   ·   " + "  ".join(flags)]

	_speed_button.text = SPEED_LABELS[_speed]
	_refresh_supply()

	for m in sim.modules:
		var info: Label = _cell_info.get(m.id, null)
		if info != null:
			info.text = _module_status(m)


func _refresh_supply() -> void:
	_credits.text = "%s ₢" % _thousands(sim.credits)

	# Fatura ve eksik yan yana durur: oyuncunun neyi neden ismarladigini
	# gormek icin baska bir ekrana gitmesi gerekmez.
	var bill := sim.pending_bill()
	var short := sim.shortfall()
	var parts: Array[String] = []
	for rid in content.block_order:
		var r := content.get_resource(rid)
		var missing := int(short.get(rid, 0))
		parts.append("%s %d/%d%s" % [
			r.display_name, sim.amount_of(rid), int(bill.get(rid, 0)),
			"" if missing <= 0 else "  (eksik %d)" % missing])
	_bill.text = "  ·  ".join(parts)

	var planned := sim.planned_count()
	_commit_button.text = "İnşa Et (%d)" % planned if planned > 0 else "İnşa Et"
	_commit_button.disabled = planned == 0

	var items := _plan_block_order()
	var cost := content.order_cost(_supplier_id(), items) if not items.is_empty() else -1
	if items.is_empty():
		_order_button.text = "Sipariş Ver"
		_order_button.disabled = true
		_order_button.tooltip_text = "Eksik malzeme yok ya da depoda yer kalmadı."
	else:
		_order_button.text = "Sipariş — %s ₢" % _thousands(cost)
		_order_button.disabled = cost > sim.credits
		_order_button.tooltip_text = _order_tooltip(items, cost)

	var water := _plan_water_order()
	var water_cost := content.order_cost(_supplier_id(), water) if not water.is_empty() else -1
	if water.is_empty():
		_water_button.text = "Su Siparişi"
		_water_button.disabled = true
		_water_button.tooltip_text = "Su deposunda yer yok — önce su tankı kur."
	else:
		_water_button.text = "Su %s — %s ₢" % [
			_fmt(int(water["water"]), "water"), _thousands(water_cost)]
		_water_button.disabled = water_cost > sim.credits

	var fuel := _plan_fuel_order()
	var fuel_cost := content.order_cost(_supplier_id(), fuel) if not fuel.is_empty() else -1
	if fuel.is_empty():
		_fuel_button.text = "Hazır Yakıt Siparişi"
		_fuel_button.disabled = true
		_fuel_button.tooltip_text = "Yakıt deposunda yer yok — önce kriyojenik tank kur."
	else:
		_fuel_button.text = "Hazır Yakıt %s — %s ₢" % [
			_fmt(int(fuel["propellant"]), "propellant"), _thousands(fuel_cost)]
		_fuel_button.disabled = fuel_cost > sim.credits
		_fuel_button.tooltip_text = "Elektrolize gerek kalmadan hazır yakıt. Kilogramı pahalı ve kargo hacmi üç kat — zincir kurmak uzun vadede ucuzdur."
		_water_button.tooltip_text = _order_tooltip(water, water_cost)

	var in_transit := 0
	var berthed := 0
	for o in sim.orders:
		if o.state == Sim.OrderState.BERTHED:
			berthed += 1
		else:
			in_transit += 1
	var line := "sipariş: %d yolda · %d dokta   ·   iskele %d" % [
		in_transit, berthed, sim.berth_total()]
	if sim.port_locked:
		line += "   ·   LİMAN KİLİTLİ (depo dolu)"
	var awaiting := sim.awaiting_count()
	if awaiting > 0:
		line += "   ·   %d modül malzeme bekliyor" % awaiting
	_orders_label.text = line


func _order_tooltip(items: Dictionary, cost: int) -> String:
	var s := content.get_supplier(_supplier_id())
	var lines: Array[String] = []
	for rid in items.keys():
		lines.append("%s  %s" % [_res_name(String(rid)), _fmt(int(items[rid]), String(rid))])
	lines.append("kargo hacmi %d/%d" % [content.order_payload(items), s.max_payload])
	lines.append("transit %d tick · toplam %s ₢" % [s.transit_ticks, _thousands(cost)])
	return "\n".join(lines)


func _thousands(value: int) -> String:
	var text := str(absi(value))
	var out := ""
	while text.length() > 3:
		out = "." + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return ("-" if value < 0 else "") + text + out


func _module_status(m: Sim.StationModule) -> String:
	var d := content.get_module(m.def_id)
	if m.state == Sim.ModuleState.PLANNED:
		return "TASARI\n" + _cost_text(d)
	if m.state == Sim.ModuleState.AWAITING:
		# Neyin eksik oldugunu SOYLE. "Malzeme bekliyor" tek basina, oyuncuyu
		# neyi ismarlayacagini tahmin etmeye birakir.
		var missing: Array[String] = []
		for rid in d.cost.keys():
			var lack := int(d.cost[rid]) - sim.amount_of(String(rid))
			if lack > 0:
				missing.append("%s %d" % [_res_name(String(rid)), lack])
		return "BEKLİYOR\n" + ("eksik: " + ", ".join(missing) if not missing.is_empty() else _cost_text(d))
	if m.state == Sim.ModuleState.BUILDING:
		return "inşa %d/%d" % [m.build_progress, d.build_ticks]

	# Durum satiri yalnizca bir sey ANLATIYORSA yazilir. Bir tankin "boşta"
	# olmasi haber degil; hucrede yer kaplamasin.
	var lines: Array[String] = []
	if m.state == Sim.ModuleState.STALLED:
		lines.append("DURDU · " + _stall_text(m.stall_reason))
	elif d.has_process():
		if m.state == Sim.ModuleState.RUNNING:
			lines.append("çalışıyor %d/%d" % [m.cycle_progress, d.process.cycle_ticks])
		else:
			lines.append("boşta")

	if d.power_solar > 0:
		lines.append("+%d Wh" % (d.power_solar if sim.sunlit else 0))
	if d.battery_capacity > 0 and sim.battery_capacity > 0:
		lines.append("şarj %d%%" % (sim.battery_charge * 100 / sim.battery_capacity))
	if d.heat_reject > 0:
		lines.append("-%d ısı" % d.heat_reject)
	for rid in d.storage.keys():
		lines.append("%s %s" % [_res_name(String(rid)), _fmt(sim.amount_of(String(rid)), String(rid))])

	# Hucre sabit boyutludur; tasan metin kirpilir. Kirpilmadan once kesmek
	# yarim satir gostermekten iyidir — ayrinti zaten arac ipucunda.
	if lines.size() > MAX_CELL_LINES:
		lines.resize(MAX_CELL_LINES)
		lines[MAX_CELL_LINES - 1] = lines[MAX_CELL_LINES - 1] + " …"
	return "\n".join(lines)


## Bir modulun insa faturasi, hucreye sigacak kisalikta.
func _cost_text(d: ContentDb.ModuleDef) -> String:
	var parts: Array[String] = []
	for rid in content.block_order:
		if d.cost.has(rid):
			parts.append("%s%d" % [_res_name(rid).substr(0, 1), int(d.cost[rid])])
	return "bedava" if parts.is_empty() else " ".join(parts)


## Durma sebebinin kisa karsiligi. Oyuncunun ekranda okuyup ne yapacagini
## anlayabilmesi gerekir; "DURDU" tek basina hata gibi gorunuyor.
func _stall_text(reason: int) -> String:
	match reason:
		Sim.StallReason.INPUT: return "girdi yok"
		Sim.StallReason.OUTPUT_FULL: return "depo dolu"
		Sim.StallReason.POWER: return "enerji yetmiyor"
		Sim.StallReason.HEAT: return "ısı atılamıyor"
		Sim.StallReason.BLACKOUT: return "karartma"
		Sim.StallReason.OVERHEAT: return "aşırı ısınma"
		Sim.StallReason.NO_FUEL: return "yakıt yok"
		Sim.StallReason.NO_BERTH: return "iskele dolu"
		_: return "bilinmiyor"


func _module_tooltip(d: ContentDb.ModuleDef) -> String:
	var lines: Array[String] = []
	lines.append(d.display_name)
	if d.description != "":
		lines.append(d.description)
	lines.append("%d port · %d tick inşa" % [d.port_count, d.build_ticks])
	if d.has_process():
		var p := d.process
		for rid in p.inputs.keys():
			lines.append("girdi  %s %s" % [_res_name(String(rid)), _fmt(int(p.inputs[rid]), String(rid))])
		for rid in p.outputs.keys():
			lines.append("çıktı  %s %s" % [_res_name(String(rid)), _fmt(int(p.outputs[rid]), String(rid))])
		if p.credits_per_cycle > 0:
			lines.append("gelir  %s ₢ / çevrim" % _thousands(p.credits_per_cycle))
		lines.append("çevrim %d tick · %d Wh · %d ısı/tick" % [
			p.cycle_ticks, p.energy_per_cycle, p.heat_per_tick])
	if d.needs_berth:
		lines.append("çevrim boyunca bir iskele tutar")
	if d.power_use > 0:
		lines.append("tüketim %d Wh/tick" % d.power_use)
	if d.power_solar > 0:
		lines.append("üretim %d Wh/tick (güneşte)" % d.power_solar)
	if d.heat_reject > 0:
		lines.append("ısı atımı %d/tick" % d.heat_reject)
	if d.drag_area > 0:
		lines.append("sürükleme alanı %d" % d.drag_area)
	return "\n".join(lines)


# --------------------------------------------------------------- yardimcilar ---

func _res_name(rid: String) -> String:
	var r := content.get_resource(rid)
	return rid if r == null else r.display_name


## Ic tamsayi degeri gosterim birimine cevirir. Kayan nokta KULLANMAZ.
func _fmt(value: int, rid: String) -> String:
	var r := content.get_resource(rid)
	if r == null or r.scale <= 1:
		return str(value)
	var whole := value / r.scale
	var frac := (value % r.scale) * 10 / r.scale
	return "%d.%d %s" % [whole, frac, r.unit]


func _category_color(category: String) -> Color:
	match category:
		"power": return Color(0.98, 0.82, 0.35)
		"thermal": return Color(0.95, 0.55, 0.45)
		"storage": return Color(0.45, 0.72, 0.95)
		"process": return Color(0.55, 0.9, 0.65)
		"structure": return Color(0.68, 0.7, 0.74)
		"logistics": return Color(0.75, 0.65, 0.95)
		"propulsion": return Color(0.95, 0.7, 0.5)
		"sink": return Color(0.6, 0.65, 0.6)
		"trade": return Color(0.55, 0.85, 0.8)
		"service": return Color(0.95, 0.85, 0.55)
		_: return Color(0.9, 0.92, 0.95)
