class_name Telemetry
extends Node
## Teknik telemetri: kare suresi, CPU bolumleri, render, bellek, hatalar.
##
## Oturum basina bir JSONL dosyasi. Kare basina satir YAZILMAZ: 10 saniyelik
## pencerede kareler toplanir, pencere basina tek "perf" satiri cikar (kayit
## kucuk kalsin, olcum olculeni bozmasin). Ayrica:
##   "session"  acilista cihaz, GPU, ekran, build
##   "spike"    SPIKE_MS'den uzun kare: o karenin bolumleri ve ekran
##              ("freeze": true = sekme gorunurken GAP_MS'i asan kare: donma)
##   "error"    motor/betik hatalari (OS.add_logger) ve web'de JS hatalari,
##              WebGL baglam kaybi (GPU coktu ya da surucu sifirlandi)
##   "stages"   asamali olcum (stage_begin/stage/stage_end): acilis, "Devam et",
##              haritanin acilisi — her adimin suresi ve o adimdaki cizim
##   "prev_open" onceki oturum temiz kapanmadan bitti (cokme, sekme kapatildi
##              ya da tarayici oldurdu): son bilinen bellek ve ekran
## Kayit 30 sn'de bir ve odak kaybinda sunucuya EKLENIR (log.php ofset
## denetimli ekleme ucu); sunucu Starfarer'in log.php'si, bkz.
## tools/telemetry/server/log.php.
##
## Ortalama tek basina yaniltir: saniyede bir 200 ms'lik takilma ortalamayi
## pek dusurmez ama oyuncunun hissettigi odur. Bu yuzden p50/p95/p99/en kotu.
##
## Ayar res://telemetry.json (tools/telemetry/install.ps1 yazar, git'e girmez):
## { "endpoint", "web", "native" }. Dosya yoksa ya da basliksiz (test) ise
## kapali; editorde de kapali.

const CONFIG_PATH := "res://telemetry.json"
const WINDOW_SEC := 10.0
const UPLOAD_SEC := 30.0
const SPIKE_MS := 100.0
const GAP_MS := 2000.0            ## bundan uzun kare: sekme arka plandaysa bekleme, gorunurse DONMA
const BIG_SPIKE_MS := 500.0       ## bundan uzun kare MAX_SPIKES dolsa da yazilir
const MAX_FRAMES := 2400          ## pencere tamponu (240 fps x 10 sn)
const MAX_SPIKES := 20            ## pencere basina en cok spike satiri
const MAX_BIG_SPIKES := 20        ## pencere basina en cok buyuk spike satiri (ayri kota)
const MAX_PENDING := 1 << 20      ## gonderilemeyen bayt siniri (asilirsa perf satirlari dusur)
const DEVICE_PATH := "user://telemetry_device"
const OPEN_KEY := "doe_telemetry_open"    ## web: localStorage; native: user:// dosyasi
const OPEN_PATH := "user://telemetry_open.json"
const NAME_PATH := "user://telemetry_name"   ## testcinin verdigi cihaz adi

## Testcinin verdigi ad ("Ali – Pixel 7"); kimlik rastgele oldugu icin
## hangi kaydin kimin oldugunu en kesin bu soyler. Bos olabilir.
var device_name := ""

var enabled := false
## Ana sahne verir: () -> Dictionary (ekran, hiz, modul/gemi sayisi, kamera ...).
var context: Callable
## Ana sahne verir: () -> String (o anki ekranin adi; kare basina cagrilir).
var screen_name: Callable

var _endpoint := ""
var _token := ""
var _device := ""
var _file := ""
var _pending := PackedByteArray()
var _sent := 0
var _http: HTTPRequest
var _busy := false
var _upload_off := false
var _dropped := 0
var _window_sec := WINDOW_SEC
var _upload_sec := UPLOAD_SEC
var _upload_left := UPLOAD_SEC
var _window_left := WINDOW_SEC
var _last_usec := 0
var _web := false

# Pencere birikimi
var _ms := PackedFloat32Array()
var _worst := 0.0
var _gaps := 0
var _sec_sum := { "sim": 0.0, "view": 0.0, "ui": 0.0, "save": 0.0, "render_cpu": 0.0, "render_gpu": 0.0, "draw": 0.0 }
var _sec_max := { "sim": 0.0, "view": 0.0, "ui": 0.0, "save": 0.0, "render_cpu": 0.0, "render_gpu": 0.0, "draw": 0.0 }
## Cizim suresi: motorun frame_pre_draw..frame_post_draw arasi (butun gorunum
## alanlari, arayuz dahil). Ilk cizimde shader derleme ve ag/doku yukleme de
## buradadir; render_cpu onu gormez (yalniz ana gorunum, bir kare gecikmeli).
var _draw_t0 := 0
var _draw_usec := 0              ## oturum boyunca toplam (asamali olcum farkini alir)
var _draw_last := 0.0            ## son cizim (ms); frame() okur ve sifirlar
var _stages := {}                ## grup -> { last, t0, draw, ms, dr, extra }
var _steps := 0
var _draw_sum := 0.0
var _draw_max := 0.0
var _prim_max := 0.0
var _obj_max := 0.0
var _screens := {}
## Adli parca olcumleri (ornegin "info:yakit" yenileme suresi): ad -> [n, toplam ms, en kotu ms].
var _parts := {}
## Adli sayaclar (ornegin zengin metin atamasi / atlanan): ad -> adet.
var _counts := {}
var _spikes := 0
var _spikes_cut := 0
var _big_spikes := 0             ## BIG_SPIKE_MS'i asan, yazilan kare sayisi
var _freezes := 0                ## sekme gorunurken GAP_MS'i asan kare sayisi
var _away := false               ## native: odak kaybi goruldu (sonraki uzun kare bekleme sayilir)
var _errors := {}                ## anahtar -> { msg, n }
var _catcher: _Catcher
var _vp_rid: RID
var _ua_done := false            ## web: modelli cihaz satiri yazildi mi


## Motor ve betik hatalari. Logger her is parcaciginda cagrilabilir: kilitli.
class _Catcher extends Logger:
	var mutex := Mutex.new()
	var items: Array = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		var msg := rationale if rationale != "" else code
		# Konum: varsa GDScript yigininin en ustu (push_error'in C++ yeri degil).
		var at := "%s:%d %s" % [file.get_file(), line, function]
		for bt in script_backtraces:
			if bt != null and bt.get_frame_count() > 0:
				at = "%s:%d %s" % [bt.get_frame_file(0).get_file(), bt.get_frame_line(0), bt.get_frame_function(0)]
				break
		_push({ "kind": ["error", "warning", "script", "shader"][clampi(error_type, 0, 3)],
			"msg": msg.substr(0, 300), "at": at })

	func _log_message(message: String, error: bool) -> void:
		if error:
			_push({ "kind": "stderr", "msg": message.strip_edges().substr(0, 300), "at": "" })

	func _push(e: Dictionary) -> void:
		mutex.lock()
		if items.size() < 200:
			items.append(e)
		mutex.unlock()

	func take() -> Array:
		mutex.lock()
		var out := items
		items = []
		mutex.unlock()
		return out


func _ready() -> void:
	_web = OS.has_feature("web")
	if FileAccess.file_exists(NAME_PATH):
		device_name = FileAccess.get_file_as_string(NAME_PATH).strip_edges().substr(0, 40)
	# Editor ikilisiyle yalniz DOE_TELEMETRY=1 iken (deneme); DOE_TELEMETRY_FAST=1
	# pencereyi 2 sn'ye, gonderimi 3 sn'ye indirir.
	var forced := OS.get_environment("DOE_TELEMETRY") == "1"
	if DisplayServer.get_name() == "headless" or (OS.has_feature("editor") and not forced) \
			or not FileAccess.file_exists(CONFIG_PATH):
		return
	if OS.get_environment("DOE_TELEMETRY_FAST") == "1":
		_window_sec = 2.0
		_upload_sec = 3.0
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if not cfg is Dictionary:
		return
	_endpoint = String(cfg.get("endpoint", ""))
	_token = String(cfg.get("web" if _web else "native", ""))
	if _endpoint == "" or _token == "":
		return
	enabled = true
	_device = _device_id()
	var t := Time.get_datetime_dict_from_system(true)
	_file = "%04d%02d%02d-%02d%02d%02d-b%d.jsonl" % [t.year, t.month, t.day, t.hour, t.minute, t.second,
		int(BuildInfo.info().get("build", 0))]
	_http = HTTPRequest.new()
	_http.timeout = 20.0
	add_child(_http)
	_http.request_completed.connect(_on_uploaded)
	_vp_rid = get_viewport().get_viewport_rid()
	RenderingServer.frame_pre_draw.connect(func() -> void: _draw_t0 = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void:
		if _draw_t0 > 0:
			var d := Time.get_ticks_usec() - _draw_t0
			_draw_usec += d
			_draw_last += d / 1000.0)
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	_catcher = _Catcher.new()
	OS.add_logger(_catcher)
	if _web:
		_install_js_hooks()
	_check_previous()
	_mark_open()
	_write(_session_line())
	if OS.get_environment("DOE_TELEMETRY_TESTERR") == "1":
		push_error("telemetri deneme hatasi")
	_last_usec = Time.get_ticks_usec()
	_window_left = _window_sec
	_upload_left = _upload_sec


## Ana menudeki "Cihaz adi" alani. Degisince kayda bir "device" satiri dusulur.
func set_device_name(n: String) -> void:
	n = n.strip_edges().substr(0, 40)
	if n == device_name:
		return
	device_name = n
	var f := FileAccess.open(NAME_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(n)
	if enabled:
		_write({ "ev": "device", "name": n })


func _exit_tree() -> void:
	if _catcher != null:
		OS.remove_logger(_catcher)


func _notification(what: int) -> void:
	if not enabled:
		return
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			# Sekme arka plana ya da uygulama askiya: elde olani hemen gonder.
			_away = true
			_flush_window()
			_upload()
		NOTIFICATION_WM_CLOSE_REQUEST:
			_flush_window()
			_write({ "ev": "end" })
			_upload()
			_mark_closed()


## Ana sahnenin _process'inin sonunda, karede bir kez: bolum sureleri (ms)
## ve bu karede isletilen sim adimi. sim: simulasyon adimlari; view: 3B
## sahnenin esitlenmesi; ui: arayuz yenilemesi; save: otomatik kayit.
## render_*: bir onceki karenin cizimi (motor olcer; web'de GPU genelde 0).
func frame(sim_ms: float, view_ms: float, ui_ms: float, save_ms: float, steps: int) -> void:
	if not enabled:
		return
	var now := Time.get_ticks_usec()
	var ms := (now - _last_usec) / 1000.0
	_last_usec = now
	var dt := ms / 1000.0
	var long := ms >= GAP_MS
	if long and _was_hidden(ms):
		# Sekme arka planda kaldi: kare degil bekleme. Pencere de bastan.
		_gaps += 1
		dt = 0.0
	else:
		# Sekme gorunurken GAP_MS'i asan kare gercek donmadir (oyuncu bekledi):
		# olcume girer ve satiri kota dolsa da yazilir. Eskiden o da "bekleme"
		# sayilip atiliyordu; tasarim ekranindaki 2-3 sn'lik donmalar kayitta
		# yoktu (2026-12-28).
		if long:
			_freezes += 1
		if _ms.size() < MAX_FRAMES:
			_ms.append(ms)
		_worst = maxf(_worst, ms)
		var rc := RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid)
		var rg := RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
		_add("sim", sim_ms)
		_add("view", view_ms)
		_add("ui", ui_ms)
		_add("save", save_ms)
		_add("render_cpu", rc)
		_add("render_gpu", rg)
		var dr := _draw_last
		_draw_last = 0.0
		_add("draw", dr)
		_steps += steps
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_draw_sum += draws
		_draw_max = maxf(_draw_max, draws)
		_prim_max = maxf(_prim_max, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		_obj_max = maxf(_obj_max, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		var scr: String = screen_name.call() if screen_name.is_valid() else "?"
		_screens[scr] = int(_screens.get(scr, 0)) + 1
		if ms >= SPIKE_MS:
			# Surekli agir ekranda (her kare > SPIKE_MS) kota birkac saniyede
			# dolar; asil uzun kareler ayri kotadan yazilir, donmalar hep.
			var big := ms >= BIG_SPIKE_MS and _big_spikes < MAX_BIG_SPIKES
			if _spikes < MAX_SPIKES or big or long:
				if ms >= BIG_SPIKE_MS:
					_big_spikes += 1
				else:
					_spikes += 1
				var line := { "ev": "spike", "ms": _r(ms), "startup": Time.get_ticks_msec() < 8000, "sim": _r(sim_ms), "view": _r(view_ms), "ui": _r(ui_ms),
					"save": _r(save_ms),
					"render_cpu": _r(rc), "render_gpu": _r(rg), "draw": _r(dr), "steps": steps, "draws": int(draws),
					"screen": scr, "ctx": _ctx() }
				if long:
					line["freeze"] = true
				# Karenin olculen bolumleri disinda kalan is (dokunus isleyicileri):
				# o ana dek bu pencerede olculen adli parcalarin en kotusu ipucu verir.
				if ms >= BIG_SPIKE_MS and not _parts.is_empty():
					var worst := {}
					for k in _parts.keys():
						worst[k] = snappedf(float((_parts[k] as Array)[2]), 0.1)
					line["parts_max"] = worst
				_write(line)
			else:
				_spikes_cut += 1
	_window_left -= dt
	if _window_left <= 0.0:
		_flush_window()
	_upload_left -= dt
	if _upload_left <= 0.0:
		_upload_left = _upload_sec
		_upload()


## Uzun kare sirasinda sekme gizlendi mi (ya da uygulama odagi birakti mi)?
## Web: sayfa gorunurlugu bu karenin suresi icinde degistiyse evet (degisim
## anini JS tutar, _install_js_hooks). Native: odak kaybi bildirimi geldiyse.
func _was_hidden(frame_ms: float) -> bool:
	if _web:
		var v: Variant = JavaScriptBridge.eval(
			"(document.hidden || (performance.now() - (window.__doeVis || -1e12)) < %d) ? 1 : 0" % int(frame_ms + 500.0), true)
		return v != null and int(v) == 1
	var a := _away
	_away = false
	return a


## Asamali olcum: bir isin (acilis, harita acilisi) adim adim suresi. stage()
## son isaretten bu yana geceni o ada yazar; arada cizim olduysa onu da ayri
## tutar. stage_end tek "stages" satiri yazar. Grup acik degilse stage() bos.
func stage_begin(group: String, extra := {}) -> void:
	if not enabled:
		return
	var now := Time.get_ticks_usec()
	_stages[group] = { "last": now, "t0": now, "draw": _draw_usec, "ms": {}, "dr": {}, "extra": extra }


func stage(group: String, name: String) -> void:
	var g: Variant = _stages.get(group)
	if g == null:
		return
	var now := Time.get_ticks_usec()
	g["ms"][name] = snappedf(float(g["ms"].get(name, 0.0)) + (now - int(g["last"])) / 1000.0, 0.1)
	var d := _draw_usec - int(g["draw"])
	if d > 0:
		g["dr"][name] = snappedf(float(g["dr"].get(name, 0.0)) + d / 1000.0, 0.1)
	g["last"] = now
	g["draw"] = _draw_usec


func stage_end(group: String) -> void:
	var g: Variant = _stages.get(group)
	if g == null:
		return
	_stages.erase(group)
	var line := { "ev": "stages", "name": group,
		"total": snappedf((int(g["last"]) - int(g["t0"])) / 1000.0, 0.1), "ms": g["ms"], "draw": g["dr"] }
	line.merge(g["extra"])
	_write(line)
	# Hemen gonder: kisa denemeler (ac, bak, kapat) 30 sn'lik gonderimi beklemez.
	_upload()


## Bir kod parcasinin suresi (ms). Pencere basina n/ort/en kotu yazilir.
func part(name: String, ms: float) -> void:
	if not enabled:
		return
	var p: Array = _parts.get(name, [0, 0.0, 0.0])
	p[0] = int(p[0]) + 1
	p[1] = float(p[1]) + ms
	p[2] = maxf(float(p[2]), ms)
	_parts[name] = p


func count(name: String, n := 1) -> void:
	if enabled:
		_counts[name] = int(_counts.get(name, 0)) + n


## Oyun kaydinin kopyasi: yavas ani bilgisayarda birebir kosmak icin
## (tools/telemetry/save_from_log.js cikarir). Sikistirilir; cok buyukse atlanir.
const SAVE_MAX := 700000

func snapshot(data: Dictionary) -> void:
	if not enabled:
		return
	var raw := JSON.stringify(data).to_utf8_buffer()
	var z := Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))
	if z.length() > SAVE_MAX:
		_write({ "ev": "save", "skipped": z.length() })
		return
	_write({ "ev": "save", "bytes": raw.size(), "gz": z }, true)


func _add(k: String, v: float) -> void:
	_sec_sum[k] = float(_sec_sum[k]) + v
	_sec_max[k] = maxf(float(_sec_max[k]), v)


func _flush_window() -> void:
	_window_left = _window_sec
	_collect_errors()
	if _web and not _ua_done:
		_write_ua()
	var n := _ms.size()
	if n == 0:
		_reset_window()
		return
	var sorted := _ms.duplicate()
	sorted.sort()
	var sum := 0.0
	for v in sorted:
		sum += v
	var mean := sum / n
	var line := {
		"ev": "perf", "frames": n, "fps": _r(1000.0 / mean if mean > 0.0 else 0.0),
		"ms_avg": _r(mean), "ms_p50": _r(sorted[n / 2]), "ms_p95": _r(sorted[mini(n - 1, n * 95 / 100)]),
		"ms_p99": _r(sorted[mini(n - 1, n * 99 / 100)]), "ms_max": _r(_worst),
		"steps": _steps, "gaps": _gaps, "freezes": _freezes, "spikes": _spikes + _big_spikes + _spikes_cut,
		"draws_avg": _r(_draw_sum / n), "draws_max": int(_draw_max), "prims_max": int(_prim_max),
		"objs_max": int(_obj_max), "screens": _screens.duplicate(), "mem": _memory(), "ctx": _ctx(),
	}
	for k in _sec_sum.keys():
		line[k + "_avg"] = _r(float(_sec_sum[k]) / n)
		line[k + "_max"] = _r(float(_sec_max[k]))
	if not _parts.is_empty():
		var parts := {}
		for k in _parts.keys():
			var p: Array = _parts[k]
			parts[k] = { "n": p[0], "avg": snappedf(float(p[1]) / maxi(int(p[0]), 1), 0.001),
				"max": snappedf(float(p[2]), 0.001) }
		line["parts"] = parts
	if not _counts.is_empty():
		line["counts"] = _counts.duplicate()
	if _dropped > 0:
		line["dropped"] = _dropped
	_write(line, true)
	_mark_open(line)
	_reset_window()


func _reset_window() -> void:
	_ms.clear()
	_worst = 0.0
	_gaps = 0
	for k in _sec_sum.keys():
		_sec_sum[k] = 0.0
		_sec_max[k] = 0.0
	_steps = 0
	_draw_sum = 0.0
	_draw_max = 0.0
	_prim_max = 0.0
	_obj_max = 0.0
	_screens = {}
	_parts = {}
	_counts = {}
	_spikes = 0
	_spikes_cut = 0
	_big_spikes = 0
	_freezes = 0


## Bellek (MB). static: motorun kendi ayirdigi (web'de WASM yiginin buyuk
## kismi); video: doku + tampon. Web'de Chrome JS yiginini da verir.
func _memory() -> Dictionary:
	const MB := 1048576.0
	var m := {
		"static": _r(Performance.get_monitor(Performance.MEMORY_STATIC) / MB),
		"static_max": _r(Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / MB),
		"video": _r(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB),
		"texture": _r(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB),
		"buffer": _r(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
	}
	if _web:
		var js: Variant = JavaScriptBridge.eval(
			"(function(){var p=performance.memory;return p?JSON.stringify({u:p.usedJSHeapSize,l:p.jsHeapSizeLimit}):'';})()", true)
		if js is String and js != "":
			var d: Variant = JSON.parse_string(js)
			if d is Dictionary:
				m["js_heap"] = _r(float(d.get("u", 0)) / MB)
				m["js_limit"] = _r(float(d.get("l", 0)) / MB)
	return m


func _ctx() -> Dictionary:
	var c: Dictionary = context.call() if context.is_valid() else {}
	c["max_fps"] = Engine.max_fps
	return c


func _session_line() -> Dictionary:
	var info := BuildInfo.info()
	var line := {
		"ev": "session", "unix": int(Time.get_unix_time_from_system()), "device": _device, "name": device_name,
		"version": info.get("version", ""), "build": info.get("build", 0), "commit": info.get("commit", ""),
		"os": OS.get_name(), "model": OS.get_model_name(), "cpu": OS.get_processor_name(),
		"cores": OS.get_processor_count(), "locale": OS.get_locale(),
		"gpu": RenderingServer.get_video_adapter_name(), "gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"gpu_api": RenderingServer.get_video_adapter_api_version(),
		"renderer": String(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")),
		"screen": str(DisplayServer.screen_get_size()), "screen_scale": DisplayServer.screen_get_scale(),
		"window": str(get_window().size), "mobile": OS.has_feature("web_android") or OS.has_feature("web_ios")
			or OS.has_feature("mobile"),
	}
	if _web:
		var ua: Variant = JavaScriptBridge.eval("navigator.userAgent", true)
		line["ua"] = String(ua) if ua != null else ""
		var dm: Variant = JavaScriptBridge.eval("navigator.deviceMemory || 0", true)
		line["device_mem_gb"] = dm if dm != null else 0
		# Tarayicinin gizlemedigi gercek GPU adi (Adreno, Mali, Apple GPU ...).
		var gl: Variant = JavaScriptBridge.eval("""(function(){try{
			var g=document.createElement('canvas').getContext('webgl');
			var e=g&&g.getExtension('WEBGL_debug_renderer_info');
			return e?(g.getParameter(e.UNMASKED_VENDOR_WEBGL)+' | '+g.getParameter(e.UNMASKED_RENDERER_WEBGL)):'';
		}catch(x){return '';}})()""", true)
		line["webgl"] = String(gl) if gl != null else ""
	return line


## Web: JS hatalari, yakalanmamis promise'lar ve WebGL baglam kaybi bir
## diziye toplanir; pencere basina bosaltilir.
func _install_js_hooks() -> void:
	JavaScriptBridge.eval("""(function(){
		if (window.__doeErr) return;
		window.__doeErr = [];
		var add = function(s){ if (window.__doeErr.length < 50) window.__doeErr.push(String(s).slice(0, 300)); };
		window.addEventListener('error', function(e){ add('js: ' + e.message + ' @' + (e.filename||'').split('/').pop() + ':' + e.lineno); });
		window.addEventListener('unhandledrejection', function(e){ add('promise: ' + (e.reason && e.reason.message || e.reason)); });
		var c = document.querySelector('canvas');
		if (c) {
			c.addEventListener('webglcontextlost', function(){ add('webglcontextlost'); });
			c.addEventListener('webglcontextrestored', function(){ add('webglcontextrestored'); });
		}
		window.addEventListener('pagehide', function(){ try { localStorage.removeItem('%s'); } catch(e) {} });
		// Sayfa gorunurlugunun son degistigi an: uzun karenin bekleme mi donma mi
		// oldugunu ayirir (Telemetry._was_hidden).
		window.__doeVis = document.hidden ? performance.now() : -1e12;
		var vis = function(){ window.__doeVis = performance.now(); };
		document.addEventListener('visibilitychange', vis);
		document.addEventListener('freeze', vis);
		document.addEventListener('resume', vis);
		// Chrome: tarayici kimlik metni modeli gizler ("Android 10; K"); model
		// ayrica, izin istemeyen bu arabirimden sorulur (asenkron).
		if (navigator.userAgentData && navigator.userAgentData.getHighEntropyValues) {
			navigator.userAgentData.getHighEntropyValues(['model', 'platformVersion', 'architecture', 'fullVersionList'])
				.then(function(v){ window.__doeUA = JSON.stringify({ model: v.model || '', platform: v.platform || '',
					platform_version: v.platformVersion || '', arch: v.architecture || '', mobile: !!v.mobile,
					browser: (v.fullVersionList || []).map(function(b){ return b.brand + ' ' + b.version; }).join(', ') }); })
				.catch(function(){ window.__doeUA = '{}'; });
		} else {
			window.__doeUA = '{}';
		}
	})()""" % OPEN_KEY, true)


## Web: modeli iceren cihaz satiri (sorunun cevabi gelince, bir kez).
func _write_ua() -> void:
	var js: Variant = JavaScriptBridge.eval("window.__doeUA || ''", true)
	if not js is String or js == "":
		return
	_ua_done = true
	var d: Variant = JSON.parse_string(js)
	var line: Dictionary = d if d is Dictionary else {}
	line["ev"] = "device"
	line["name"] = device_name
	_write(line)


func _collect_errors() -> void:
	var items: Array = _catcher.take() if _catcher != null else []
	if _web:
		var js: Variant = JavaScriptBridge.eval("JSON.stringify((window.__doeErr||[]).splice(0))", true)
		if js is String:
			var arr: Variant = JSON.parse_string(js)
			if arr is Array:
				for s in arr:
					items.append({ "kind": "web", "msg": String(s), "at": "" })
	# Ayni hata pencerede bir kez, sayisiyla.
	var seen := {}
	for e: Dictionary in items:
		var k := "%s|%s|%s" % [e["kind"], e["msg"], e["at"]]
		if seen.has(k):
			seen[k]["n"] = int(seen[k]["n"]) + 1
		else:
			seen[k] = { "ev": "error", "kind": e["kind"], "msg": e["msg"], "at": e["at"], "n": 1 }
	for k in seen.keys():
		var line: Dictionary = seen[k]
		line["screen"] = screen_name.call() if screen_name.is_valid() else "?"
		_write(line)


# --- onceki oturum -------------------------------------------------------------

## Acik oturum isareti: son pencerenin ozeti. Temiz kapanista silinir (web'de
## pagehide, masaustunde pencere kapatma). Acilista hala duruyorsa onceki
## oturum yarida bitti.
func _mark_open(last := {}) -> void:
	var mark := JSON.stringify({ "file": _device + "-" + _file, "unix": int(Time.get_unix_time_from_system()),
		"build": BuildInfo.info().get("build", 0), "fps": last.get("fps", 0), "mem": last.get("mem", {}),
		"screens": last.get("screens", {}), "ctx": last.get("ctx", {}) })
	if _web:
		JavaScriptBridge.eval("try{localStorage.setItem('%s', %s);}catch(e){}" % [OPEN_KEY, JSON.stringify(mark)], true)
	else:
		var f := FileAccess.open(OPEN_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(mark)


func _mark_closed() -> void:
	if _web:
		JavaScriptBridge.eval("try{localStorage.removeItem('%s');}catch(e){}" % OPEN_KEY, true)
	elif FileAccess.file_exists(OPEN_PATH):
		DirAccess.remove_absolute(OPEN_PATH)


func _check_previous() -> void:
	var raw := ""
	if _web:
		var v: Variant = JavaScriptBridge.eval("(function(){try{return localStorage.getItem('%s')||'';}catch(e){return '';}})()" % OPEN_KEY, true)
		raw = String(v) if v != null else ""
	elif FileAccess.file_exists(OPEN_PATH):
		raw = FileAccess.get_file_as_string(OPEN_PATH)
	if raw == "":
		return
	var d: Variant = JSON.parse_string(raw)
	if d is Dictionary:
		var line: Dictionary = d
		line["ev"] = "prev_open"
		_write(line)


# --- kayit ve gonderim ---------------------------------------------------------

func _write(line: Dictionary, droppable := false) -> void:
	if droppable and _pending.size() > MAX_PENDING:
		_dropped += 1
		return
	if not line.has("t"):
		line["t"] = _r(Time.get_ticks_msec() / 1000.0)
	_pending.append_array((JSON.stringify(line) + "\n").to_utf8_buffer())


func _upload() -> void:
	if _busy or _upload_off or _pending.is_empty():
		return
	var url := "%s?t=%s&d=%s&f=%s&o=%d" % [_endpoint, _token.uri_encode(), _device, _file, _sent]
	var n := _pending.size()
	var err := _http.request_raw(url, PackedStringArray(["Content-Type: application/x-ndjson"]), HTTPClient.METHOD_POST,
		_pending.slice(0, n))
	if err == OK:
		_busy = true
		_http.set_meta("n", n)


func _on_uploaded(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false

	var text := body.get_string_from_utf8()
	var n := int(_http.get_meta("n", 0))
	if result != HTTPRequest.RESULT_SUCCESS:
		return    # ag yok: sonraki turda yeniden
	if code == 200:
		# Cevap "ok <yeni boyut>"; okunamazsa gonderilen kadar ilerlenir.
		_pending = _pending.slice(n)
		_sent = int(text.substr(3).strip_edges()) if text.begins_with("ok ") else _sent + n
		return
	if code == 409 and text.contains("dosyada "):
		# Sunucu ofseti farkli (onceki gonderimin cevabi kayboldu): sunucuya uy.
		var have := int(text.get_slice("dosyada ", 1).get_slice(",", 0))
		if have > _sent:
			_pending = _pending.slice(mini(have - _sent, _pending.size()))
			_sent = have
			return
	if code >= 400:
		# Yapilandirma hatasi (token), kota (507) ya da sunucu hatasi: bu
		# oturumda gonderme; kayit yine de yerelde birikmez (MAX_PENDING).
		_upload_off = true


func _device_id() -> String:
	if FileAccess.file_exists(DEVICE_PATH):
		var s := FileAccess.get_file_as_string(DEVICE_PATH).strip_edges()
		if s.length() >= 8:
			return s
	var id := ""
	for i in 6:
		id += "%02x" % (randi() % 256)
	var f := FileAccess.open(DEVICE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(id)
	return id


static func _r(v: float) -> float:
	return roundf(v * 10.0) / 10.0
