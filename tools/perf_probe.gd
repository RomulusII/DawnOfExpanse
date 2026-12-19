extends SceneTree
## Grafik olcumu (yerel): dolu usu kurar, isinma karelerinden sonra N kare
## boyunca kare suresi, cizim CPU/GPU suresi, cizim cagrisi ve bellek olcer.
##
##   godot --path . --resolution 1080x1920 --script res://tools/perf_probe.gd -- [dusuk] [golge] [kare=300]
##
## Dikey esitleme ve kare tavani kapali: kare suresi gercek is yukudur. Tek
## satir JSON basar ("PERF {...}"). Masaustu GPU'su telefondan cok hizlidir;
## mutlak degerler degil, oncesi/sonrasi farki anlamlidir.

var main: Node
var frame := 0
var low := false
var shade := false
var count := 300
var warm := 150
var _t0 := 0
var _ms: Array[float] = []
var _cpu := 0.0
var _gpu := 0.0
var _draws := 0
var _prims := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	low = args.has("dusuk")
	shade = args.has("golge")
	for a in args:
		if String(a).begins_with("kare="):
			count = int(String(a).substr(5))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.persist = false
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 1:
		main._on_continue_pressed()
	if frame == 3:
		main._new_run("easy")
		main._has_run = true
		main._sync_view(true)
		main.sim.run_ticks(150 if shade else 120)
		main.low_gfx = low
		main._apply_antialias()
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	if frame < warm:
		return false
	var vp := root.get_viewport_rid()
	if frame == warm:
		_t0 = Time.get_ticks_usec()
		return false
	var now := Time.get_ticks_usec()
	_ms.append((now - _t0) / 1000.0)
	_t0 = now
	_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_prims += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if _ms.size() < count:
		return false
	var sorted := _ms.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in _ms:
		sum += v
	var n := float(_ms.size())
	var out := {
		"dusuk": low, "golge": shade, "kare": _ms.size(),
		"ms_ort": snappedf(sum / n, 0.01),
		"ms_p95": snappedf(sorted[int(n * 0.95)], 0.01),
		"fps": snappedf(1000.0 * n / sum, 0.1),
		"render_cpu_ms": snappedf(_cpu / n, 0.01),
		"render_gpu_ms": snappedf(_gpu / n, 0.01),
		"draws": int(_draws / n),
		"prims": int(_prims / n),
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"texture_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"buffer_mb": snappedf(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, 0.1),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"gpu": RenderingServer.get_video_adapter_name(),
	}
	print("PERF ", JSON.stringify(out))
	quit()
	return false
