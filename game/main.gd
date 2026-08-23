extends Control
## [3] Sunum katmani.
##
## Bu katman simulasyonun durumunu OKUR ve ona KOMUT gonderir; ic durumunu asla
## dogrudan yazmaz (docs/02, §2). Godot'a bagimli tek katman burasidir —
## GraphEdit degistirilse bile core/ ve data/ etkilenmez.

const TICK_RATES := [0, 2, 8]           ## duraklat / 1x / 4x  (tick / saniye)
const SPEED_LABELS := ["||", "1x", "4x"]
const REPLAY_PATH := "user://son_kosu.json"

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
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# --- ust bilgi seridi
	var header := PanelContainer.new()
	var header_box := VBoxContainer.new()
	header.add_child(header_box)
	root.add_child(header)

	var title := Label.new()
	title.text = content.scenario.display_name
	header_box.add_child(title)

	_status = Label.new()
	header_box.add_child(_status)
	_goal = Label.new()
	header_box.add_child(_goal)

	# --- graf alani
	_graph = GraphEdit.new()
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.show_grid = true
	_graph.right_disconnects = true
	_graph.connection_request.connect(_on_connection_request)
	_graph.disconnection_request.connect(_on_disconnection_request)
	root.add_child(_graph)

	# --- alt kontrol seridi
	var footer := VBoxContainer.new()
	root.add_child(footer)

	_build_bar = HFlowContainer.new()
	footer.add_child(_build_bar)
	for pid in content.process_order:
		var p := content.get_process(pid)
		var b := Button.new()
		b.text = p.display_name
		b.tooltip_text = _process_tooltip(p)
		b.pressed.connect(_on_build_pressed.bind(pid))
		b.set_meta("process_id", pid)
		_build_bar.add_child(b)

	var controls := HBoxContainer.new()
	footer.add_child(controls)

	_speed_button = Button.new()
	_speed_button.custom_minimum_size = Vector2(64, 0)
	_speed_button.pressed.connect(_on_speed_pressed)
	controls.add_child(_speed_button)

	var reset := Button.new()
	reset.text = "Yeniden basla"
	reset.pressed.connect(_on_reset_pressed)
	controls.add_child(reset)

	var save := Button.new()
	save.text = "Kaydi disa aktar"
	save.tooltip_text = "Kosuyu replay olarak yazar: " + REPLAY_PATH
	save.pressed.connect(_on_save_pressed)
	controls.add_child(save)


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
	gn.position_offset = Vector2(160 * (_views.size() % 4), 200 * (_views.size() / 4))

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
	gn.add_child(info)

	_graph.add_child(gn)
	_views[n.id] = gn
	_ports[n.id] = { "in": in_res, "out": out_res }


func _refresh() -> void:
	var v := content.scenario.victory
	_status.text = "tick %d    enerji %d/%d Wh    hiz %s" % [
		sim.tick, sim.energy_used, sim.energy_generated, SPEED_LABELS[_speed]]

	if sim.won:
		_goal.text = "TAMAMLANDI — skor: %d tick" % sim.win_tick
	else:
		_goal.text = "%s: %s / %s per saat    surdurme %d/%d" % [
			_res_name(v.resource),
			_fmt(sim.current_rate_per_hour(), v.resource),
			_fmt(v.rate_per_hour, v.resource),
			sim.sustain_progress(), v.sustain_ticks]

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
		return "insa ediliyor %d/%d" % [n.build_progress, p.build_ticks]

	var lines: Array[String] = []
	match n.state:
		Sim.NodeState.RUNNING:
			if p.is_generator():
				lines.append("uretiyor  +%d Wh/tick" % p.energy_out_per_tick)
			else:
				lines.append("calisiyor %d/%d" % [n.cycle_progress, p.cycle_ticks])
		Sim.NodeState.STALLED:
			lines.append("DURDU")
		_:
			lines.append("bosta")

	for rid in p.inputs.keys():
		lines.append("  < %s %s" % [_res_name(rid), _fmt(int(n.buf_in.get(rid, 0)), String(rid))])
	for rid in p.outputs.keys():
		lines.append("  > %s %s" % [_res_name(rid), _fmt(int(n.buf_out.get(rid, 0)), String(rid))])
	return "\n".join(lines)


func _process_tooltip(p: ContentDb.ProcessDef) -> String:
	var lines: Array[String] = []
	lines.append("%d tick insa, %d tick cevrim" % [p.build_ticks, p.cycle_ticks])
	for rid in p.inputs.keys():
		lines.append("girdi  %s %s" % [_res_name(rid), _fmt(int(p.inputs[rid]), String(rid))])
	for rid in p.outputs.keys():
		lines.append("cikti  %s %s" % [_res_name(rid), _fmt(int(p.outputs[rid]), String(rid))])
	if p.energy_per_cycle > 0:
		lines.append("enerji %d Wh/cevrim" % p.energy_per_cycle)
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
