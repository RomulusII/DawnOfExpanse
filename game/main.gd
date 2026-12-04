extends Node
## [3] Sunum katmani — Safak Istasyonu, 3D yorunge ussu gorunumu.
##
## Bu katman simulasyonun durumunu OKUR ve ona KOMUT gonderir; ic durumunu asla
## dogrudan yazmaz (docs/02, §2). Godot'a bagimli tek katman burasidir.
##
## Iki mod vardir (docs/05):
## - IZLEME: kamera ussun guneyinde, egik. Module dokunmak bilgisini acar.
## - TASARIM: kamera tepeye gecer. Eklenen taslaklar silik yesil, sokulecekler
##   silik kirmizi gorunur; geri al / yinele; Kabul Et ya da Iptal ile cikilir.
##   Taslaklar simulasyonun bir KOPYASI uzerinde denenir (Sim.clone), boylece
##   "buraya takilir mi" sorusunu kurallarin tek sahibi olan core/ cevaplar.
##   Kabulde taslak eylemleri gercek kosuya aynen uygulanir ve insaat baslar.

## Duraklat / 1x / 2x / 4x  (tick / saniye). Duraklatmak skor saatini de durdurur:
## skor = tick sayisi ve tick yalnizca simulasyon ilerlerken artar.
const TICK_RATES := [0, 2, 4, 8]
const SPEED_LABELS := ["II", "1×", "2×", "4×"]
const REPLAY_PATH := "user://son_kosu.json"

## Mantiksal cozunurluk mobil hedefe gore 1080x1920 (project.godot). Yazi
## boyutlari mantiksal olcege gore verilir.
const FONT_BASE := 30
const FONT_TITLE := 40
const FONT_SMALL := 25
const TOUCH_HEIGHT := 84
const MAX_CELL_LINES := 4
const UNDO_LIMIT := 200

const C_PANEL := Color(0.027, 0.04, 0.07, 0.78)
const C_ACCENT := Color(1.0, 0.48, 0.1)
const C_DIM := Color(0.62, 0.68, 0.76)
const C_WARN := Color(1.0, 0.55, 0.47)
const C_OK := Color(0.5, 0.89, 0.66)

var content: ContentDb
var sim: Sim
var replay: Replay
var view: BaseView

var _speed := 0
var _last_tick_msec := 0
var _layout_key := ""

## Tasarim modu durumu
var design := false
var _draft: Sim = null
var _ops: Array = []                 ## taslak eylemleri, uygulanma sirasinda
var _undo: Array = []                ## onceki _ops kopyalari
var _redo: Array = []
var _tool := "solar"                 ## secili modul tipi ya da "remove"
var _selected_module := 0            ## izleme modunda incelenen modul

# --- arayuz dugumleri
var _ui: Control
var _title: Label
var _clock: Label
var _speed_buttons: Array[Button] = []
var _compass: Button
var _goal: Label
var _status: Label
var _power: Label
var _heat: Label
var _bars: GridContainer
var _bar_rows: Dictionary = {}       ## kaynak_id -> [Label, ProgressBar, Label]
var _fps: Label

var _view_bar: Control
var _credits: Label
var _bill: Label
var _orders_label: Label
var _order_button: Button
var _water_button: Button
var _fuel_button: Button

var _design_bar: Control
var _design_tag: Label
var _undo_button: Button
var _redo_button: Button
var _palette: HBoxContainer
var _palette_buttons: Dictionary = {}

var _inspector: PanelContainer
var _inspect_label: Label
var _inspect_actions: HBoxContainer

var _toast: Label
var _toast_left := 0.0


func _ready() -> void:
	var loader := ContentLoader.new()
	content = loader.load_all()
	if not loader.errors.is_empty():
		push_error("Icerik yuklenemedi: %s" % str(loader.errors))

	view = BaseView.new()
	var pressurized := {}
	for mid in content.module_order:
		pressurized[mid] = content.get_module(mid).pressurized
	view.setup(pressurized)
	add_child(view)
	view.cell_tapped.connect(_on_cell_tapped)
	view.camera_turned.connect(_on_camera_turned)

	_new_run()
	_build_ui()
	_sync_view(true)
	_refresh()


func _new_run() -> void:
	sim = Sim.new(content)
	replay = Replay.new()
	replay.scenario_id = content.scenario.id
	replay.seed_value = content.scenario.seed_value
	_speed = 0
	_last_tick_msec = 0
	_layout_key = ""
	if design:
		_exit_design()


# --------------------------------------------------------------------- UI ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = _make_theme()
	layer.add_child(_ui)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 0)
	_ui.add_child(root)

	# --- ust: us durumu (HUD)
	var top := _panel()
	root.add_child(top)
	var top_box := _vbox(4)
	top.add_child(_margin(top_box, 20, 12))

	var row := _hbox(10)
	top_box.add_child(row)
	var titles := _vbox(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(titles)
	_title = Label.new()
	_title.text = content.scenario.station_name + " · LEO"
	_title.add_theme_font_size_override("font_size", FONT_TITLE)
	_title.clip_text = true
	titles.add_child(_title)
	_clock = _label(FONT_SMALL, C_DIM)
	titles.add_child(_clock)
	for i in TICK_RATES.size():
		var b := _button(SPEED_LABELS[i], _on_speed_selected.bind(i), Vector2(88, TOUCH_HEIGHT))
		b.tooltip_text = "Duraklat — skor saati de durur" if i == 0 else "Simülasyon hızı"
		row.add_child(b)
		_speed_buttons.append(b)
	_compass = _button("K", view.reset_north, Vector2(TOUCH_HEIGHT, TOUCH_HEIGHT))
	_compass.tooltip_text = "Kamerayı yeniden güneyden kuzeye çevir"
	row.add_child(_compass)

	_goal = _label(FONT_BASE)
	top_box.add_child(_goal)
	_power = _label(FONT_SMALL)
	top_box.add_child(_power)
	_heat = _label(FONT_SMALL)
	top_box.add_child(_heat)
	_status = _label(FONT_SMALL, C_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_box.add_child(_status)

	# Depolama: iki sutunlu kucuk kartlar — ad + stok/kapasite, altinda ince cubuk.
	_bars = GridContainer.new()
	_bars.columns = 2
	_bars.add_theme_constant_override("h_separation", 24)
	_bars.add_theme_constant_override("v_separation", 4)
	top_box.add_child(_bars)
	for rid in content.resource_order:
		var cellbox := _vbox(0)
		cellbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var val := _label(FONT_SMALL - 2, C_DIM)
		val.clip_text = true
		var pb := ProgressBar.new()
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 8)
		cellbox.add_child(val)
		cellbox.add_child(pb)
		_bars.add_child(cellbox)
		_bar_rows[rid] = [val, pb]

	# --- orta: 3D sahne gorunur kalir; dokunuslar kameraya gecer
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)

	_toast = _label(FONT_BASE)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 10)
	_toast.visible = false
	root.add_child(_toast)

	_inspector = _panel()
	_inspector.visible = false
	root.add_child(_inspector)
	var ib := _vbox(6)
	_inspector.add_child(_margin(ib, 20, 10))
	_inspect_label = _label(FONT_SMALL)
	_inspect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ib.add_child(_inspect_label)
	_inspect_actions = _hbox(10)
	ib.add_child(_inspect_actions)

	# --- alt: izleme modu cubugu (tedarik + mod gecisi)
	_view_bar = _panel()
	root.add_child(_view_bar)
	var vb := _vbox(6)
	_view_bar.add_child(_margin(vb, 20, 10))
	_credits = _label(FONT_BASE)
	vb.add_child(_credits)
	_bill = _label(FONT_SMALL, C_DIM)
	_bill.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_bill)
	var r1 := _hbox(10)
	vb.add_child(r1)
	_order_button = _button("Sipariş Ver", _on_order_pressed)
	r1.add_child(_order_button)
	_water_button = _button("Su Siparişi", _on_water_pressed)
	r1.add_child(_water_button)
	_fuel_button = _button("Hazır Yakıt", _on_fuel_pressed)
	vb.add_child(_fuel_button)
	_orders_label = _label(FONT_SMALL, C_DIM)
	_orders_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_orders_label)
	var r2 := _hbox(10)
	vb.add_child(r2)
	var design_b := _button("Tasarım", _enter_design)
	design_b.add_theme_color_override("font_color", C_ACCENT)
	design_b.tooltip_text = "Kamera tepeye geçer; modül ekle/sök, sonra Kabul Et."
	r2.add_child(design_b)
	r2.add_child(_button("Baştan", _on_reset_pressed))
	var save := _button("Kaydet", _on_save_pressed)
	save.tooltip_text = "Koşuyu replay olarak yazar: " + REPLAY_PATH
	r2.add_child(save)
	_fps = _label(FONT_SMALL - 4, C_DIM)
	vb.add_child(_fps)

	# --- alt: tasarim modu cubugu
	_design_bar = _panel()
	_design_bar.visible = false
	root.add_child(_design_bar)
	var db := _vbox(8)
	_design_bar.add_child(_margin(db, 20, 10))
	var acts := _hbox(10)
	db.add_child(acts)
	_undo_button = _button("↶ Geri al", _design_undo)
	_undo_button.tooltip_text = "Geri al (Ctrl+Z)"
	acts.add_child(_undo_button)
	_redo_button = _button("Yinele ↷", _design_redo)
	_redo_button.tooltip_text = "Yinele (Ctrl+Y)"
	acts.add_child(_redo_button)
	acts.add_child(_button("İptal", _cancel_design))
	var accept := _button("Kabul et", _accept_design)
	accept.add_theme_color_override("font_color", C_ACCENT)
	acts.add_child(accept)
	_design_tag = _label(FONT_SMALL, C_DIM)
	db.add_child(_design_tag)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 190)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	db.add_child(scroll)
	_palette = _hbox(8)
	scroll.add_child(_palette)
	_add_palette_button("remove", "Sök", "taslağı ya da modülü kaldır")
	for mid in content.module_order:
		var d := content.get_module(mid)
		if d.is_root:
			continue
		_add_palette_button(mid, d.short_name, _cost_text(d))


func _add_palette_button(tool: String, title: String, sub: String) -> void:
	var b := Button.new()
	b.toggle_mode = true
	b.text = "%s\n%s" % [title, sub]
	b.custom_minimum_size = Vector2(200, 170)
	b.add_theme_font_size_override("font_size", FONT_SMALL)
	b.pressed.connect(_set_tool.bind(tool))
	if tool != "remove":
		b.tooltip_text = _module_tooltip(content.get_module(tool))
	_palette.add_child(b)
	_palette_buttons[tool] = b


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_BASE
	var panel := StyleBoxFlat.new()
	panel.bg_color = C_PANEL
	panel.border_color = Color(1, 1, 1, 0.1)
	panel.set_border_width_all(1)
	t.set_stylebox("panel", "PanelContainer", panel)
	return t


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


func _margin(child: Control, h: int, v: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", h)
	m.add_theme_constant_override("margin_right", h)
	m.add_theme_constant_override("margin_top", v)
	m.add_theme_constant_override("margin_bottom", v)
	m.add_child(child)
	return m


func _vbox(sep: int) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


func _hbox(sep: int) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	return b


func _label(size: int, color := Color(0.91, 0.93, 0.96)) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable, min_size := Vector2(0, TOUCH_HEIGHT)) -> Button:
	var b := Button.new()
	b.text = text
	b.clip_text = true
	b.custom_minimum_size = min_size
	if min_size.x == 0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------ dongu ---

func _process(delta: float) -> void:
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
	_sync_view()
	_refresh()
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.visible = false


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_SPACE:
		_on_speed_selected(1 if _speed == 0 else 0)
	elif design and k.ctrl_pressed and k.keycode == KEY_Z:
		if k.shift_pressed:
			_design_redo()
		else:
			_design_undo()
	elif design and k.ctrl_pressed and k.keycode == KEY_Y:
		_design_redo()
	elif design and k.keycode == KEY_ESCAPE:
		_cancel_design()


## Tek giris noktasi: her oyuncu eylemi hem simulasyona hem replay'e gider.
## Kayit ile oynanan kosunun ayrisamamasi bu tekillige bagli.
func _do(action: Dictionary) -> bool:
	var at_tick := sim.tick
	if not sim.apply_action(action):
		return false
	replay.record(at_tick, action)
	return true


# ---------------------------------------------------------------- gorunum ---

## 3D yerlesimi yalnizca bir sey degistiyse yeniden kurar (modul eklendi,
## sokuldu, insaat bitti...). Her kare kurmak gereksiz is olurdu.
func _sync_view(force := false) -> void:
	var entries := _layout_entries()
	var parts: Array[String] = []
	for e in entries:
		parts.append("%s@%d,%d:%d" % [e["def"], e["x"], e["y"], e["look"]])
	var key := "|".join(parts) + ("#d" if design else "")
	if design:
		key += "#" + _tool + "#" + str(_ops.size()) + "#" + str(_undo.size())
	if key != _layout_key or force:
		_layout_key = key
		view.show_layout(entries)
		view.set_valid_cells(_valid_cells() if design else [])
	view.set_sunlit(sim.sunlit)
	view.set_ground_track(sim.tick)


func _layout_entries() -> Array:
	var out: Array = []
	if not design:
		for m in sim.modules:
			out.append(_entry(m, BaseView.Look.OK if m.is_built() else BaseView.Look.BUILD))
		return out
	for m in _draft.modules:
		var real := sim.get_module(m.id)
		if real == null or real.def_id != m.def_id:
			out.append(_entry(m, BaseView.Look.ADD))
		else:
			out.append(_entry(real, BaseView.Look.OK if real.is_built() else BaseView.Look.BUILD))
	for m in sim.modules:
		var d := _draft.get_module(m.id)
		if d == null or d.def_id != m.def_id:
			out.append(_entry(m, BaseView.Look.REMOVE))
	return out


func _entry(m: Sim.StationModule, look: int) -> Dictionary:
	return { "id": m.id, "def": m.def_id, "x": m.x, "y": m.y, "look": look }


func _on_camera_turned(yaw: float) -> void:
	# Pusula metni kuzeyin ekranda hangi yone dustugunu gosterir.
	_compass.text = "K" if absf(yaw) < 0.05 else "K↺"


# ------------------------------------------------------------- dokunuslar ---

func _on_cell_tapped(cell: Vector2i) -> void:
	if design:
		_design_tap(cell)
		return
	var m := sim.module_at(cell.x, cell.y)
	if m == null:
		_close_inspector()
		return
	_open_inspector(m.id)


func _open_inspector(module_id: int) -> void:
	_selected_module = module_id
	_inspector.visible = true
	for c in _inspect_actions.get_children():
		c.queue_free()
	var fluids := sim.purgeable(module_id)
	if not fluids.is_empty():
		_inspect_actions.add_child(_button("Boşalt", _on_purge.bind(module_id)))
	var m := sim.get_module(module_id)
	if m != null and m.is_built() and not content.get_module(m.def_id).is_root:
		_inspect_actions.add_child(_button("Durdur" if m.enabled else "Çalıştır", _on_toggle.bind(module_id)))
	_inspect_actions.add_child(_button("Kapat ×", _close_inspector))
	_refresh_inspector()


func _on_purge(module_id: int) -> void:
	_do({ "type": "purge", "module": module_id })


func _on_toggle(module_id: int) -> void:
	var m := sim.get_module(module_id)
	if m != null:
		_do({ "type": "toggle", "module": module_id, "enabled": not m.enabled })
		_open_inspector(module_id)


func _close_inspector() -> void:
	_selected_module = 0
	_inspector.visible = false


func _refresh_inspector() -> void:
	if _selected_module == 0:
		return
	var m := sim.get_module(_selected_module)
	if m == null:
		_close_inspector()
		return
	var d := content.get_module(m.def_id)
	var head := "%s%s" % [d.display_name, "" if m.enabled else "  (durduruldu)"]
	_inspect_label.text = head + "\n" + _module_status(m).replace("\n", "  ·  ")


func _toast_msg(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_left = 2.8


# ------------------------------------------------------------ tasarim modu ---

func _enter_design() -> void:
	design = true
	_close_inspector()
	_ops = []
	_undo.clear()
	_redo.clear()
	_draft = sim.clone()
	view.set_design(true)
	_view_bar.visible = false
	_design_bar.visible = true
	_set_tool(_tool)


func _exit_design() -> void:
	design = false
	_draft = null
	_ops = []
	_undo.clear()
	_redo.clear()
	view.set_design(false)
	if _view_bar != null:
		_view_bar.visible = true
		_design_bar.visible = false
	_layout_key = ""


func _cancel_design() -> void:
	var changed := not _ops.is_empty()
	_exit_design()
	if changed:
		_toast_msg("Değişiklikler iptal edildi")


## Taslak eylemleri gercek kosuya sirasiyla uygulanir, ardindan insaat
## onaylanir: malzeme kuyruguna girer, fatura siparis panelinde cikar.
func _accept_design() -> void:
	var applied := 0
	var failed := false
	for op in _ops:
		if _do(op):
			applied += 1
		else:
			failed = true
			break
	if sim.planned_count() > 0:
		_do({ "type": "commit" })
	_exit_design()
	if failed:
		_toast_msg("Bazı değişiklikler uygulanamadı (üs bu arada değişti)")
	elif applied > 0:
		_toast_msg("Tasarım kabul edildi — malzeme gelince inşaat başlar")


func _set_tool(tool: String) -> void:
	_tool = tool
	for k in _palette_buttons.keys():
		(_palette_buttons[k] as Button).set_pressed_no_signal(k == tool)
	_layout_key = ""


## Taslagi gercek kosunun taze bir kopyasina _ops'u uygulayarak yeniden kurar.
## Uygulanamayan eylem (kosu bu arada degisti) dusurulur.
func _rebuild_draft() -> void:
	_draft = sim.clone()
	var kept: Array = []
	for op in _ops:
		if _draft.apply_action(op):
			kept.append(op)
	_ops = kept


func _push_change(new_ops: Array) -> bool:
	var old := _ops.duplicate()
	_ops = new_ops
	_rebuild_draft()
	if _ops.size() != new_ops.size():
		_ops = old
		_rebuild_draft()
		return false
	_undo.append(old)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()
	_layout_key = ""
	return true


func _design_undo() -> void:
	if not design or _undo.is_empty():
		return
	_redo.append(_ops.duplicate())
	_ops = _undo.pop_back()
	_rebuild_draft()
	_layout_key = ""


func _design_redo() -> void:
	if not design or _redo.is_empty():
		return
	_undo.append(_ops.duplicate())
	_ops = _redo.pop_back()
	_rebuild_draft()
	_layout_key = ""


func _design_tap(cell: Vector2i) -> void:
	var here := _draft.module_at(cell.x, cell.y)
	if _tool == "remove":
		if here != null:
			var d := content.get_module(here.def_id)
			if d.is_root:
				_toast_msg("%s sökülemez" % d.display_name)
			elif not _push_change(_ops + [{ "type": "remove", "module": here.id }]):
				_toast_msg("Önce üzerine takılı modülleri sök")
			return
		# Kirmizi (sokulecek) module dokunmak onu geri getirir.
		var gone := sim.module_at(cell.x, cell.y)
		if gone != null:
			var trimmed: Array = []
			for op in _ops:
				if not (op["type"] == "remove" and int(op["module"]) == gone.id):
					trimmed.append(op)
			if trimmed.size() != _ops.size() and _push_change(trimmed):
				_toast_msg("%s geri getirildi" % content.get_module(gone.def_id).display_name)
		return

	if here != null:
		_toast_msg("%s · bu hücre dolu" % content.get_module(here.def_id).display_name)
		return
	var action := _attach_action_for(cell, _tool)
	if action.is_empty():
		_toast_msg(_why_not(cell, _tool))
		return
	_push_change(_ops + [action])


## Hucreye bu tipi takmak icin gecerli bir "attach" eylemi (yoksa bos).
## Komsulardan, port butcesi o yone izin veren ilki ebeveyn olur.
func _attach_action_for(cell: Vector2i, def_id: String) -> Dictionary:
	var d := content.get_module(def_id)
	if d == null or d.is_root:
		return {}
	if d.max_instances >= 0 and _draft.instance_count(def_id) >= d.max_instances:
		return {}
	for dir in Fixed.DIRS:
		# Komsu, hucrenin TERS yonundedir: komsudan hucreye bakan yon `dir`.
		var nx := cell.x - Fixed.dir_delta_x(dir)
		var ny := cell.y - Fixed.dir_delta_y(dir)
		var n := _draft.module_at(nx, ny)
		if n != null and _draft.can_attach(n.id, dir, def_id):
			return { "type": "attach", "parent": n.id, "dir": dir, "module": def_id }
	return {}


func _why_not(cell: Vector2i, def_id: String) -> String:
	var d := content.get_module(def_id)
	if d.max_instances >= 0 and _draft.instance_count(def_id) >= d.max_instances:
		return "%s en fazla %d adet olabilir" % [d.display_name, d.max_instances]
	if d.requires_module != "" and not _draft.has_module_type(d.requires_module):
		return "%s için önce %s gerekli" % [d.display_name, content.get_module(d.requires_module).display_name]
	for dir in Fixed.DIRS:
		if _draft.module_at(cell.x - Fixed.dir_delta_x(dir), cell.y - Fixed.dir_delta_y(dir)) != null:
			return "Buradaki komşunun bu yönde boş portu yok"
	return "Modül, üsse bitişik bir hücreye konmalı"


func _valid_cells() -> Array:
	var out: Array = []
	if _draft == null or _tool == "remove":
		return out
	var seen := {}
	for m in _draft.modules:
		for dir in Fixed.DIRS:
			var c := Vector2i(m.x + Fixed.dir_delta_x(dir), m.y + Fixed.dir_delta_y(dir))
			if seen.has(c) or _draft.module_at(c.x, c.y) != null:
				continue
			seen[c] = true
			if not _attach_action_for(c, _tool).is_empty():
				out.append(c)
	return out


# ---------------------------------------------------------------- HUD ---

## Bir modul kumesinin TAM KAPASITEDEKI isi/guc dengesi: her surec ayni anda
## calisirsa radyatorler yetiyor mu? Anlik deger yaniltir — duran surec isi
## uretmez, bu yuzden "saglikli" gorunen us yuk binince durabilir.
func _capacity_stats(modules: Array) -> Dictionary:
	var s := { "heat": 0, "reject": 0, "use": 0, "solar": 0, "battery": 0, "storage": {} }
	for m in modules:
		var d := content.get_module(m.def_id)
		s["heat"] += d.heat_out + (d.process.heat_per_tick if d.has_process() else 0)
		s["reject"] += d.heat_reject
		s["use"] += d.power_use + (d.process.energy_per_tick() if d.has_process() else 0)
		s["solar"] += d.power_solar
		s["battery"] += d.battery_capacity
		for rid in d.storage.keys():
			s["storage"][rid] = int(s["storage"].get(rid, 0)) + int(d.storage[rid])
	return s


func _refresh() -> void:
	var v := content.scenario.victory
	if sim.won:
		_goal.text = "KİLOMETRE TAŞI — %d tick" % sim.win_tick
	else:
		_goal.text = "Hedef: %s %s / %s saatte · %d/%d" % [
			_res_name(v.resource),
			_fmt(sim.current_rate_per_hour(), v.resource),
			_fmt(v.rate_per_hour, v.resource),
			sim.sustain_progress(), v.sustain_ticks]

	var mins := sim.tick
	_clock.text = "T+ %d g %02d:%02d · tick %d · %s (%d) · %d km" % [
		mins / 1440, (mins % 1440) / 60, mins % 60, sim.tick,
		"güneşte" if sim.sunlit else "GÖLGEDE", sim.ticks_to_orbit_change(), sim.altitude / 1000]
	for i in _speed_buttons.size():
		_speed_buttons[i].add_theme_color_override("font_color", C_ACCENT if i == _speed else Color(0.91, 0.93, 0.96))

	# Tasarim modunda taslagin, izleme modunda kurulu usun tam kapasite dengesi.
	var shown: Array = _draft.modules if design else sim.modules
	var cap := _capacity_stats(shown)
	var battery_pct := 0
	if sim.battery_capacity > 0:
		battery_pct = sim.battery_charge * 100 / sim.battery_capacity
	var orbit_avg: int = cap["solar"] * Fixed.ORBIT_SUNLIT_TICKS / Fixed.ORBIT_TICKS
	_power.text = "Güç  şimdi %s / %s · batarya %d%%\n      tam kapasite: tüketim %s · üretim %s (yörünge ort. %s)" % [
		_kw(sim.power_used), _kw(sim.power_generated), battery_pct,
		_kw(cap["use"]), _kw(cap["solar"]), _kw(orbit_avg)]
	_power.add_theme_color_override("font_color", C_WARN if cap["use"] > orbit_avg else Color(0.91, 0.93, 0.96))
	var heat_ok: bool = cap["heat"] <= cap["reject"]
	_heat.text = "Isı  tam kapasite: üretim %s / atım %s  %s\n      şimdi %s / %s" % [
		_kw(cap["heat"]), _kw(cap["reject"]),
		"✓ yeterli" if heat_ok else "✗ %s eksik" % _kw(cap["heat"] - cap["reject"]),
		_kw(sim.heat_generated), _kw(sim.heat_capacity)]
	_heat.add_theme_color_override("font_color", C_OK if heat_ok else C_WARN)

	var flags: Array[String] = []
	if sim.brownout: flags.append("KARARTMA")
	if sim.overheat: flags.append("AŞIRI ISINMA")
	if sim.power_limited: flags.append("ENERJİ YETERSİZ")
	if sim.heat_limited: flags.append("RADYATÖR YETERSİZ")
	var stalled := 0
	for m in sim.modules:
		if m.state == Sim.ModuleState.STALLED:
			stalled += 1
	if stalled > 0:
		flags.append("%d modül durdu" % stalled)
	_status.text = "  ·  ".join(flags)
	_status.visible = not flags.is_empty()
	_status.add_theme_color_override("font_color", C_WARN)

	# Depolama: stok / kapasite. Tasarimda yeni kapasite okla gosterilir.
	for rid in _bar_rows.keys():
		var row: Array = _bar_rows[rid]
		var now_cap := sim.capacity_of(rid)
		var new_cap := int(cap["storage"].get(rid, 0))
		var amount := sim.amount_of(rid)
		var pb := row[1] as ProgressBar
		pb.max_value = maxi(now_cap, 1)
		pb.value = amount
		var txt := "%s  %s / %s" % [_res_name(rid), _fmt_short(amount, rid), _fmt_short(now_cap, rid)]
		if design and new_cap != now_cap:
			txt += " → " + _fmt_short(new_cap, rid)
		(row[0] as Label).text = txt

	_fps.text = "%d fps · %d modül" % [Engine.get_frames_per_second(), sim.modules.size()]
	if design:
		_refresh_design_bar()
	else:
		_refresh_supply()
		_refresh_inspector()


func _refresh_design_bar() -> void:
	var added := 0
	var removed := 0
	for m in _draft.modules:
		if sim.get_module(m.id) == null:
			added += 1
	for m in sim.modules:
		if _draft.get_module(m.id) == null:
			removed += 1
	var bill := {}
	for m in _draft.modules:
		if sim.get_module(m.id) != null:
			continue
		var d := content.get_module(m.def_id)
		for rid in d.cost.keys():
			bill[rid] = int(bill.get(rid, 0)) + int(d.cost[rid])
	var parts: Array[String] = []
	for rid in content.block_order:
		if bill.has(rid):
			parts.append("%s %d" % [_res_name(rid), int(bill[rid])])
	_design_tag.text = "Tasarım · +%d −%d   ·   fatura: %s" % [
		added, removed, "—" if parts.is_empty() else ", ".join(parts)]
	_undo_button.disabled = _undo.is_empty()
	_redo_button.disabled = _redo.is_empty()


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
			"" if missing <= 0 else " (eksik %d)" % missing])
	_bill.text = "  ·  ".join(parts)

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
		_water_button.tooltip_text = _order_tooltip(water, water_cost)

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

	var in_transit := 0
	var berthed := 0
	for o in sim.orders:
		if o.state == Sim.OrderState.BERTHED:
			berthed += 1
		else:
			in_transit += 1
	var line := "sipariş: %d yolda · %d dokta  ·  iskele %d" % [
		in_transit, berthed, sim.berth_total()]
	if sim.port_locked:
		line += "  ·  LİMAN KİLİTLİ (depo dolu)"
	var awaiting := sim.awaiting_count()
	if awaiting > 0:
		line += "  ·  %d modül malzeme bekliyor" % awaiting
	_orders_label.text = line


# ---------------------------------------------------------------- tedarik ---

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


func _on_speed_selected(index: int) -> void:
	_speed = index
	_last_tick_msec = Time.get_ticks_msec()


func _on_reset_pressed() -> void:
	_new_run()
	_close_inspector()


func _on_save_pressed() -> void:
	replay.save_to(REPLAY_PATH)
	_toast_msg("Kayıt yazıldı: " + REPLAY_PATH)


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



# --------------------------------------------------------------- yardimcilar ---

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


func _res_name(rid: String) -> String:
	var r := content.get_resource(rid)
	return rid if r == null else r.display_name


## Wh/tick degerini kW olarak yazar (1 tick = 1 dakika, yani Wh/tick x 60 = W).
## Isi da ayni birimle (kW) gosterilir: radyator karsilastirmasi icin tek olcek.
func _kw(wh_per_tick: int) -> String:
	return "%d kW" % (wh_per_tick * 60 / 1000)


## Kisa gosterim: ondalik yalnizca 100'un altinda.
func _fmt_short(value: int, rid: String) -> String:
	var r := content.get_resource(rid)
	if r == null or r.scale <= 1:
		return str(value)
	if value / r.scale >= 100:
		return "%d %s" % [value / r.scale, r.unit]
	return _fmt(value, rid)


## Ic tamsayi degeri gosterim birimine cevirir. Kayan nokta KULLANMAZ.
func _fmt(value: int, rid: String) -> String:
	var r := content.get_resource(rid)
	if r == null or r.scale <= 1:
		return str(value)
	var whole := value / r.scale
	var frac := (value % r.scale) * 10 / r.scale
	return "%d.%d %s" % [whole, frac, r.unit]
