class_name Sim
extends RefCounted
## [1] Deterministik tick simulasyonu.
##
## Bu sinif motora hicbir bicimde bagimli degildir: sahne, render, girdi, dosya IO
## ve kayan nokta kullanmaz. Girdi = (seed, eylem listesi); cikti = (durum, skor).
## Ayni girdi her platformda bit-birebir ayni ciktiyi vermek zorundadir.

enum NodeState { BUILDING, IDLE, RUNNING, STALLED }

## Kenarlarin varsayilan tick basina tasima kapasitesi. Dilimde tasima darbogaz
## degildir; delta-v gecikmesi ileride edge.delay uzerinden gelecek.
const DEFAULT_EDGE_RATE := 100 * Fixed.KG

class SimNode extends RefCounted:
	var id: int
	var process_id: String
	var state: int = NodeState.BUILDING
	var build_progress: int = 0
	var cycle_progress: int = 0
	var running: bool = false
	var enabled: bool = true
	var buf_in: Dictionary = {}     ## kaynak_id -> miktar
	var buf_out: Dictionary = {}

	func is_built() -> bool:
		return state != NodeState.BUILDING

class SimEdge extends RefCounted:
	var id: int
	var from_node: int
	var to_node: int
	var resource: String
	var rate: int = DEFAULT_EDGE_RATE
	var delay: int = 0              ## delta-v gecikmesi (tick); dilimde 0
	var moved_last: int = 0         ## sunum katmani icin: gecen tick tasinan miktar

var content: ContentDb
var rng: DetRng

var tick: int = 0
var nodes: Array = []               ## SimNode, id sirasinda
var edges: Array = []               ## SimEdge, id sirasinda
var _next_node_id: int = 1
var _next_edge_id: int = 1

## Enerji tick basina uretilir ve tuketilir; dilimde depolama yoktur.
var energy_generated: int = 0
var energy_used: int = 0

## Zafer takibi
var won: bool = false
var win_tick: int = -1
var _prod_window: Array[int] = []    ## son TICKS_PER_HOUR tick uretimi (zafer kaynagi)
var _prod_window_sum: int = 0
var _sustain: int = 0

var _instance_count: Dictionary = {} ## process_id -> kurulu + insa halindeki sayi


func _init(content_db: ContentDb) -> void:
	content = content_db
	rng = DetRng.new(content.scenario.seed_value)
	_prod_window.resize(Fixed.TICKS_PER_HOUR)
	_prod_window.fill(0)


# ---------------------------------------------------------------- eylemler ---

## Bir oyuncu eylemini uygular. Basarisizsa false doner ve durum degismez.
## Eylem sozlukleri replay dosyasina oldugu gibi yazilir (meta/replay.gd).
func apply_action(action: Dictionary) -> bool:
	var ok := false
	match String(action.get("type", "")):
		"build":
			ok = _do_build(String(action.get("process", "")))
		"connect":
			ok = _do_connect(int(action.get("from", 0)), int(action.get("to", 0)), String(action.get("resource", "")))
		"disconnect":
			ok = _do_disconnect(int(action.get("edge", 0)))
		"remove":
			ok = _do_remove(int(action.get("node", 0)))
		"toggle":
			ok = _do_toggle(int(action.get("node", 0)), bool(action.get("enabled", true)))
	if ok:
		# Zafer sifir oyuncu mudahalesi gerektirir: her eylem sayaci sifirlar.
		_sustain = 0
	return ok


func _do_build(process_id: String) -> bool:
	var p := content.get_process(process_id)
	if p == null:
		return false
	if p.max_instances >= 0 and int(_instance_count.get(process_id, 0)) >= p.max_instances:
		return false
	var n := SimNode.new()
	n.id = _next_node_id
	_next_node_id += 1
	n.process_id = process_id
	n.state = NodeState.BUILDING if p.build_ticks > 0 else NodeState.IDLE
	nodes.append(n)
	_instance_count[process_id] = int(_instance_count.get(process_id, 0)) + 1
	return true


func _do_connect(from_id: int, to_id: int, resource: String) -> bool:
	var a := get_node_by_id(from_id)
	var b := get_node_by_id(to_id)
	if a == null or b == null or a.id == b.id:
		return false
	var pa := content.get_process(a.process_id)
	var pb := content.get_process(b.process_id)
	if pa == null or pb == null:
		return false
	if not pa.outputs.has(resource) or not pb.inputs.has(resource):
		return false
	for e in edges:
		if e.from_node == from_id and e.to_node == to_id and e.resource == resource:
			return false
	var edge := SimEdge.new()
	edge.id = _next_edge_id
	_next_edge_id += 1
	edge.from_node = from_id
	edge.to_node = to_id
	edge.resource = resource
	edges.append(edge)
	return true


func _do_disconnect(edge_id: int) -> bool:
	for i in edges.size():
		if edges[i].id == edge_id:
			edges.remove_at(i)
			return true
	return false


func _do_remove(node_id: int) -> bool:
	for i in nodes.size():
		if nodes[i].id == node_id:
			var pid: String = nodes[i].process_id
			nodes.remove_at(i)
			_instance_count[pid] = int(_instance_count.get(pid, 1)) - 1
			var kept: Array = []
			for e in edges:
				if e.from_node != node_id and e.to_node != node_id:
					kept.append(e)
			edges = kept
			return true
	return false


func _do_toggle(node_id: int, enabled: bool) -> bool:
	var n := get_node_by_id(node_id)
	if n == null:
		return false
	n.enabled = enabled
	return true


# ------------------------------------------------------------------- tick ---

## Simulasyonu bir tick ilerletir. delta ALMAZ: gercek zaman yalnizca sunum
## katmaninda, tick arasi gorsel interpolasyon icin kullanilir.
func step() -> void:
	if won:
		return
	tick += 1
	_step_builds()
	_step_transport()
	var produced := _step_production()
	_step_victory(produced)


func run_ticks(count: int) -> void:
	for _i in count:
		if won:
			return
		step()


func _step_builds() -> void:
	# Tersane kapasitesi: ayni anda yalnizca N insaat ilerler. Dugum id sirasi
	# deterministik onceligi belirler.
	var slots := content.scenario.max_concurrent_builds
	for n in nodes:
		if slots <= 0:
			break
		if n.state != NodeState.BUILDING:
			continue
		var p := content.get_process(n.process_id)
		n.build_progress += 1
		slots -= 1
		if n.build_progress >= p.build_ticks:
			n.state = NodeState.IDLE


func _step_transport() -> void:
	for e in edges:
		e.moved_last = 0
		var src := get_node_by_id(e.from_node)
		var dst := get_node_by_id(e.to_node)
		if src == null or dst == null or not src.is_built() or not dst.is_built():
			continue
		var available := int(src.buf_out.get(e.resource, 0))
		if available <= 0:
			continue
		var dst_p := content.get_process(dst.process_id)
		var space := dst_p.cap_for(e.resource) - int(dst.buf_in.get(e.resource, 0))
		var amount := mini(mini(available, e.rate), maxi(space, 0))
		if amount <= 0:
			continue
		src.buf_out[e.resource] = available - amount
		dst.buf_in[e.resource] = int(dst.buf_in.get(e.resource, 0)) + amount
		e.moved_last = amount


## Uretim fazi. Zafer kaynagindan bu tick uretilen miktari dondurur.
func _step_production() -> int:
	# 1) Enerji uretimi. Dilimde depolama yok: havuz her tick sifirdan dolar.
	energy_generated = 0
	for n in nodes:
		if not n.is_built() or not n.enabled:
			continue
		var p := content.get_process(n.process_id)
		if p.is_generator():
			energy_generated += p.energy_out_per_tick
	var pool := energy_generated
	energy_used = 0

	# 2) Tuketiciler, dugum id sirasinda -> deterministik enerji tahsisi.
	var victory_res := content.scenario.victory.resource
	var produced := 0
	for n in nodes:
		if not n.is_built():
			continue
		var p := content.get_process(n.process_id)
		if p.is_generator():
			n.state = NodeState.RUNNING if n.enabled else NodeState.IDLE
			continue
		if not n.enabled:
			n.state = NodeState.IDLE
			n.running = false
			continue

		if not n.running:
			if _can_start(n, p):
				_consume_inputs(n, p)
				n.running = true
				n.cycle_progress = 0
			else:
				n.state = NodeState.STALLED
				continue

		var need := Fixed.div_ceil(p.energy_per_cycle, p.cycle_ticks)
		if need > pool:
			n.state = NodeState.STALLED
			continue
		pool -= need
		energy_used += need
		n.cycle_progress += 1
		n.state = NodeState.RUNNING
		if n.cycle_progress >= p.cycle_ticks:
			for rid in p.outputs.keys():
				var amount := int(p.outputs[rid])
				n.buf_out[rid] = int(n.buf_out.get(rid, 0)) + amount
				if rid == victory_res:
					produced += amount
			n.running = false
			n.cycle_progress = 0
	return produced


func _can_start(n: SimNode, p: ContentDb.ProcessDef) -> bool:
	for rid in p.inputs.keys():
		if int(n.buf_in.get(rid, 0)) < int(p.inputs[rid]):
			return false
	# Cikti tamponunda yer yoksa cevrim baslamaz -> geri basinc (backpressure).
	for rid in p.outputs.keys():
		if int(n.buf_out.get(rid, 0)) + int(p.outputs[rid]) > p.cap_for(rid):
			return false
	return true


func _consume_inputs(n: SimNode, p: ContentDb.ProcessDef) -> void:
	for rid in p.inputs.keys():
		n.buf_in[rid] = int(n.buf_in.get(rid, 0)) - int(p.inputs[rid])


func _step_victory(produced: int) -> void:
	var v := content.scenario.victory
	if v.resource == "" or v.rate_per_hour <= 0:
		return
	var slot := tick % Fixed.TICKS_PER_HOUR
	_prod_window_sum += produced - _prod_window[slot]
	_prod_window[slot] = produced
	# Olcum penceresi dolmadan zafer sayilmaz.
	if tick < Fixed.TICKS_PER_HOUR:
		_sustain = 0
		return
	if _prod_window_sum >= v.rate_per_hour:
		_sustain += 1
		if _sustain >= v.sustain_ticks:
			won = true
			win_tick = tick
	else:
		_sustain = 0


# ------------------------------------------------------------- sorgulamalar ---

func get_node_by_id(node_id: int) -> SimNode:
	for n in nodes:
		if n.id == node_id:
			return n
	return null


func instance_count(process_id: String) -> int:
	return int(_instance_count.get(process_id, 0))


## Son bir oyun-saatindeki zafer kaynagi uretimi (birim / saat).
func current_rate_per_hour() -> int:
	return _prod_window_sum


func sustain_progress() -> int:
	return _sustain


## Determinizm testleri icin durumun bit-birebir parmak izi.
func fingerprint() -> String:
	var parts: Array[String] = []
	parts.append("t=%d" % tick)
	parts.append("e=%d/%d" % [energy_used, energy_generated])
	for n in nodes:
		parts.append("n%d:%s:%d:%d:%d:%s:%s" % [
			n.id, n.process_id, n.state, n.build_progress, n.cycle_progress,
			_buf_str(n.buf_in), _buf_str(n.buf_out)])
	for e in edges:
		parts.append("e%d:%d>%d:%s:%d" % [e.id, e.from_node, e.to_node, e.resource, e.moved_last])
	parts.append("w=%d:%d:%d" % [int(won), win_tick, _prod_window_sum])
	return "|".join(parts)


func _buf_str(buf: Dictionary) -> String:
	var keys: Array = buf.keys()
	keys.sort()
	var out: Array[String] = []
	for k in keys:
		if int(buf[k]) != 0:
			out.append("%s=%d" % [k, int(buf[k])])
	return ",".join(out)
