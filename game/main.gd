extends Control
## [3] Sunum katmani.
##
## Bu katman simulasyonun durumunu OKUR ve ona KOMUT gonderir; ic durumunu asla
## dogrudan yazmaz (docs/02, §2). Godot'a bagimli tek katman burasidir —
## GraphEdit degistirilse bile core/ ve data/ etkilenmez.

const TICK_RATES := [0, 2, 8]           ## duraklat / 1x / 4x  (tick / saniye)
const SPEED_LABELS := ["II", "1x", "4x"]
const REPLAY_PATH := "user://son_kosu.json"

## Mantiksal cozunurluk mobil hedefe gore 1080x1920 (project.godot). Godot bunu
## masaustu penceresine sigdirmak icin kuculttugunden, yazi boyutlari da mantiksal
## olcege gore verilmelidir — motorun 16px varsayilani burada okunmaz kalir.
const FONT_BASE := 34
const FONT_TITLE := 48
const FONT_GOAL := 38
const TOUCH_HEIGHT := 88                ## dokunmatik icin asgari dugme yuksekligi

var content: ContentDb
var sim: Sim
var replay: Replay

var _speed := 0
var _last_tick_msec := 0

var _graph: GraphEdit
var _views: Dictionary = {}             ## sim dugum id -> GraphNode
var _ports: Dictionary = {}             ## sim dugum id -> { "in": [kaynak], "out": [kaynak] }
var _status: Label
var _goal: Label
var _hint: Label
var _speed_button: Button
var _build_bar: HFlowContainer


func _ready() -> void:
	var loader := ContentLoader.new()
	content = loader.load_all()
	if not loader.errors.is_empty():
		push_error("Icerik yuklenemedi: %s" % str(loader.errors))
	sim = Sim.new(content)
	replay = Replay.new()
	replay.scenario_id = content.scenario.id
	replay.seed_value = content.scenario.seed_value

	_build_ui()
	_refresh()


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
	_pad(header_pad, 20, 14)
	header.add_child(header_pad)
	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 8)
	header_pad.add_child(header_box)

	var title := Label.new()
	title.text = content.scenario.display_name
	title.add_theme_font_size_override("font_size", FONT_TITLE)
	header_box.add_child(title)

	_goal = Label.new()
	_goal.add_theme_font_size_override("font_size", FONT_GOAL)
	header_box.add_child(_goal)

	_status = Label.new()
	_status.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))
	header_box.add_child(_status)

	# --- graf alani
	_graph = GraphEdit.new()
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.show_grid = true
	_graph.right_disconnects = true
	_graph.minimap_enabled = false          ## kucuk ekranda yer kaplamasin
	# GraphEdit'in kendi arac cubugu tema olceginden etkilenmez ve mobil hedefte
	# dokunulamayacak kadar kucuk kalir. Yakinlastirma zaten tekerlek/kiskac ile.
	_graph.show_menu = false
	_graph.connection_request.connect(_on_connection_request)
	_graph.disconnection_request.connect(_on_disconnection_request)
	root.add_child(_graph)

	# Bos tuval hicbir sey anlatmaz: ilk adimi ekranin kendisi soylemeli.
	_hint = Label.new()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BOTH
	_hint.add_theme_color_override("font_color", Color(0.55, 0.6, 0.68))
	_hint.text = "Boş tuval — aşağıdaki düğmelerle tesis kur.\n\n" \
		+ "Önce 2x Dünya Su Sevkiyatı ve 5x Güneş Paneli.\n" \
		+ "Sonra tesislerin çıkış portundan giriş portuna\n" \
		+ "sürükleyerek akışı bağla."
	_graph.add_child(_hint)

	# --- alt kontrol seridi
	var footer := PanelContainer.new()
	root.add_child(footer)
	var footer_pad := MarginContainer.new()
	_pad(footer_pad, 20, 14)
	footer.add_child(footer_pad)
	var footer_box := VBoxContainer.new()
	footer_box.add_theme_constant_override("separation", 10)
	footer_pad.add_child(footer_box)

	_build_bar = HFlowContainer.new()
	_build_bar.add_theme_constant_override("h_separation", 10)
	_build_bar.add_theme_constant_override("v_separation", 10)
	footer_box.add_child(_build_bar)
	for pid in content.process_order:
		var p := content.get_process(pid)
		var b := Button.new()
		b.text = p.display_name
		b.tooltip_text = _process_tooltip(p)
		b.custom_minimum_size = Vector2(0, TOUCH_HEIGHT)
		b.pressed.connect(_on_build_pressed.bind(pid))
		b.set_meta("process_id", pid)
		_build_bar.add_child(b)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 10)
	footer_box.add_child(controls)

	_speed_button = Button.new()
	_speed_button.custom_minimum_size = Vector2(140, TOUCH_HEIGHT)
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
	save.tooltip_text = "Kosuyu replay olarak yazar: " + REPLAY_PATH
	save.pressed.connect(_on_save_pressed)
	controls.add_child(save)


## Mantiksal cozunurluge gore olceklenmis taban tema.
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
	_refresh()


# ---------------------------------------------------------------- eylemler ---

## Tek giris noktasi: her oyuncu eylemi hem simulasyona hem replay'e gider.
## Kayit ile oynanan kosunun ayrisamamasi bu tekillige bagli.
func _do(action: Dictionary) -> bool:
	var at_tick := sim.tick
	if not sim.apply_action(action):
		return false
	replay.record(at_tick, action)
	return true


func _on_build_pressed(process_id: String) -> void:
	if not _do({ "type": "build", "process": process_id }):
		return
	var n: Sim.SimNode = sim.nodes[sim.nodes.size() - 1]
	_add_node_view(n)


func _on_connection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	var from_id := _id_of(from_node)
	var to_id := _id_of(to_node)
	var resource: String = _ports[from_id]["out"][from_port]
	var expected: String = _ports[to_id]["in"][to_port]
	if resource != expected:
		return
	if _do({ "type": "connect", "from": from_id, "to": to_id, "resource": resource }):
		_graph.connect_node(from_node, from_port, to_node, to_port)


func _on_disconnection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	var from_id := _id_of(from_node)
	var to_id := _id_of(to_node)
	var resource: String = _ports[from_id]["out"][from_port]
	for e in sim.edges:
		if e.from_node == from_id and e.to_node == to_id and e.resource == resource:
			if _do({ "type": "disconnect", "edge": e.id }):
				_graph.disconnect_node(from_node, from_port, to_node, to_port)
			return


func _on_speed_pressed() -> void:
	_speed = (_speed + 1) % TICK_RATES.size()
	_last_tick_msec = Time.get_ticks_msec()


func _on_reset_pressed() -> void:
	sim = Sim.new(content)
	replay = Replay.new()
	replay.scenario_id = content.scenario.id
	replay.seed_value = content.scenario.seed_value
	_speed = 0
	_views.clear()
	_ports.clear()
	_graph.clear_connections()
	for child in _graph.get_children():
		if child is GraphNode:
			child.queue_free()


func _on_save_pressed() -> void:
	replay.save_to(REPLAY_PATH)


# ----------------------------------------------------------------- gorunum ---

func _add_node_view(n: Sim.SimNode) -> void:
	var p := content.get_process(n.process_id)
	var gn := GraphNode.new()
	gn.name = "n%d" % n.id
	gn.title = p.display_name
	# Yeni dugumler ust uste binmesin diye kaba bir izgaraya serpistirilir.
	# Dikey ekranda iki sutun sigar; kenar boslugu birakilmazsa ilk sutun
	# tuvalin disinda kalir. Oyuncu istedigi yere surukleyebilir — yerlesimin
	# simulasyona hicbir etkisi yoktur.
	var slot_index := _views.size()
	gn.position_offset = Vector2(40 + 380 * (slot_index % 2), 40 + 340 * (slot_index / 2))

	var in_res: Array[String] = []
	var out_res: Array[String] = []
	var slot := 0

	for rid in p.inputs.keys():
		var row := Label.new()
		row.name = "in_" + String(rid)
		row.text = "< " + _res_name(rid)
		gn.add_child(row)
		gn.set_slot(slot, true, 0, _res_color(rid), false, 0, Color.WHITE)
		in_res.append(String(rid))
		slot += 1

	for rid in p.outputs.keys():
		var row := Label.new()
		row.name = "out_" + String(rid)
		row.text = _res_name(rid) + " >"
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gn.add_child(row)
		gn.set_slot(slot, false, 0, Color.WHITE, true, 0, _res_color(rid))
		out_res.append(String(rid))
		slot += 1

	var info := Label.new()
	info.name = "info"
	info.add_theme_font_size_override("font_size", FONT_BASE - 6)
	gn.add_child(info)

	_graph.add_child(gn)
	_views[n.id] = gn
	_ports[n.id] = { "in": in_res, "out": out_res }


func _refresh() -> void:
	var v := content.scenario.victory
	_status.text = "tick %d   ·   enerji %d/%d Wh   ·   hız %s" % [
		sim.tick, sim.energy_used, sim.energy_generated, SPEED_LABELS[_speed]]

	if sim.won:
		_goal.text = "TAMAMLANDI — skor: %d tick" % sim.win_tick
	else:
		_goal.text = "Hedef: %s / %s saatte   ·   sürdürme %d/%d" % [
			_fmt(sim.current_rate_per_hour(), v.resource),
			_fmt(v.rate_per_hour, v.resource),
			sim.sustain_progress(), v.sustain_ticks]

	_hint.visible = sim.nodes.is_empty()

	_speed_button.text = SPEED_LABELS[_speed]

	for child in _build_bar.get_children():
		var pid: String = child.get_meta("process_id", "")
		var p := content.get_process(pid)
		if p == null:
			continue
		var used := sim.instance_count(pid)
		if p.max_instances >= 0:
			child.text = "%s  %d/%d" % [p.display_name, used, p.max_instances]
			child.disabled = used >= p.max_instances
		else:
			child.text = "%s  %d" % [p.display_name, used]

	for n in sim.nodes:
		var gn: GraphNode = _views.get(n.id, null)
		if gn == null:
			continue
		var info: Label = gn.get_node_or_null("info")
		if info != null:
			info.text = _node_info(n)


func _node_info(n: Sim.SimNode) -> String:
	var p := content.get_process(n.process_id)
	if n.state == Sim.NodeState.BUILDING:
		return "inşa ediliyor %d/%d" % [n.build_progress, p.build_ticks]

	var lines: Array[String] = []
	match n.state:
		Sim.NodeState.RUNNING:
			if p.is_generator():
				lines.append("üretiyor  +%d Wh/tick" % p.energy_out_per_tick)
			else:
				lines.append("çalışıyor %d/%d" % [n.cycle_progress, p.cycle_ticks])
		Sim.NodeState.STALLED:
			lines.append("DURDU")
		_:
			lines.append("boşta")

	for rid in p.inputs.keys():
		lines.append("  < %s %s" % [_res_name(rid), _fmt(int(n.buf_in.get(rid, 0)), String(rid))])
	for rid in p.outputs.keys():
		lines.append("  > %s %s" % [_res_name(rid), _fmt(int(n.buf_out.get(rid, 0)), String(rid))])
	return "\n".join(lines)


func _process_tooltip(p: ContentDb.ProcessDef) -> String:
	var lines: Array[String] = []
	lines.append("%d tick inşa, %d tick çevrim" % [p.build_ticks, p.cycle_ticks])
	for rid in p.inputs.keys():
		lines.append("girdi  %s %s" % [_res_name(rid), _fmt(int(p.inputs[rid]), String(rid))])
	for rid in p.outputs.keys():
		lines.append("çıktı  %s %s" % [_res_name(rid), _fmt(int(p.outputs[rid]), String(rid))])
	if p.energy_per_cycle > 0:
		lines.append("enerji %d Wh/çevrim" % p.energy_per_cycle)
	if p.energy_out_per_tick > 0:
		lines.append("enerji +%d Wh/tick" % p.energy_out_per_tick)
	return "\n".join(lines)


# --------------------------------------------------------------- yardimcilar ---

func _id_of(graph_node_name: StringName) -> int:
	return int(String(graph_node_name).substr(1))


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


func _res_color(rid: String) -> Color:
	match rid:
		"water": return Color(0.35, 0.65, 0.95)
		"h2": return Color(0.95, 0.45, 0.45)
		"o2": return Color(0.45, 0.9, 0.6)
		"propellant": return Color(0.95, 0.8, 0.35)
		_: return Color.WHITE
