extends SceneTree
## Headless test kosucusu.
##
##   godot --headless --path . --script res://tools/run_tests.gd [-- sirali]
##
## Varsayilan: her paket ayri bir Godot surecinde, ayni anda (cekirdek sayisi
## kadar). "sirali": hepsi bu surecte, tek tek. "paket=<yol>": yalniz o paket
## (paralel kosunun alt sureci; "sonuc=<dosya>" verilirse ozeti oraya yazar).
##
## Cikis kodu: 0 = tum testler gecti, 1 = en az bir hata.

const SUITES := [
	"res://tests/test_content.gd",
	"res://tests/test_core_purity.gd",
	"res://tests/test_conservation.gd",
	"res://tests/test_flow.gd",
	"res://tests/test_timeline.gd",
	"res://tests/test_determinism.gd",
	"res://tests/test_slice_solution.gd",
	"res://tests/test_economy.gd",
	"res://tests/test_clone.gd",
	"res://tests/test_save.gd",
	"res://tests/test_nea.gd",
	"res://tests/test_nea_hedef.gd",
	"res://tests/test_nea_tanker.gd",
	"res://tests/test_work.gd",
	"res://tests/test_unlock.gd",
	"res://tests/test_science.gd",
	"res://tests/test_science_donus.gd",
	"res://tests/test_arm.gd",
	"res://tests/test_logistics.gd",
	"res://tests/test_buyer.gd",
	"res://tests/test_belt.gd",
	"res://tests/test_sizes.gd",
	"res://tests/test_quick.gd",
	"res://tests/test_filler.gd",
	"res://tests/test_rearrange.gd",
	"res://tests/test_numfmt.gd",
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var only: Array = []
	var result_path := ""
	for a in args:
		if String(a).begins_with("paket="):
			only.append(String(a).substr(6))
		elif String(a).begins_with("sonuc="):
			result_path = String(a).substr(6)
	if not only.is_empty():
		_run_child(only, result_path)
		return
	print("")
	print("Dawn of Expanse — test kosusu")
	print("=".repeat(60))
	var started := Time.get_ticks_msec()
	var r: Array = _run_sequential(SUITES) if args.has("sirali") else _run_parallel()
	print("=".repeat(60))
	print("%d dogrulama, %d hata, %d/%d paket gecti  (%d sn)" % [
		r[0], r[1], SUITES.size() - r[2], SUITES.size(), (Time.get_ticks_msec() - started) / 1000])
	print("")
	quit(1 if r[1] > 0 else 0)


## Alt surec: verilen paketleri kosar, satirlari ve sayilari dosyaya yazar.
func _run_child(paths: Array, result_path: String) -> void:
	var lines: Array[String] = []
	var r := _run_sequential(paths, lines)
	if result_path != "":
		var f := FileAccess.open(result_path, FileAccess.WRITE)
		if f != null:
			f.store_line("%d %d %d" % r)
			for l in lines:
				f.store_line(l)
			f.close()
	quit(1 if r[1] > 0 else 0)


## Her paketi ayri surecte kosar; ciktilari paket sirasiyla basar.
func _run_parallel() -> Array:
	var dir := OS.get_user_data_dir().path_join("test_parca")
	DirAccess.make_dir_recursive_absolute(dir)
	var exe := OS.get_executable_path()
	var root := ProjectSettings.globalize_path("res://")
	var slots := maxi(2, OS.get_processor_count() - 1)
	var queue: Array = SUITES.duplicate()
	var running := {}   # pid -> paket
	var outs := {}
	for path in SUITES:
		var out := dir.path_join(String(path).get_file().get_basename() + ".txt")
		DirAccess.remove_absolute(out)
		outs[path] = out
	while not queue.is_empty() or not running.is_empty():
		while not queue.is_empty() and running.size() < slots:
			var path: String = queue.pop_front()
			var pid := OS.create_process(exe, ["--headless", "--path", root, "--script",
				"res://tools/run_tests.gd", "--", "paket=" + path, "sonuc=" + String(outs[path])])
			if pid <= 0:
				print("  HATA   %-24s surec baslatilamadi" % path.get_file().get_basename())
				continue
			running[pid] = path
		OS.delay_msec(200)
		for pid in running.keys():
			if not OS.is_process_running(pid):
				running.erase(pid)
	var total := [0, 0, 0]
	for path in SUITES:
		var f := FileAccess.open(String(outs[path]), FileAccess.READ)
		if f == null:
			print("  HATA   %-24s sonuc yok (surec coktu ya da derlenemedi)" % String(path).get_file().get_basename())
			total[1] += 1
			total[2] += 1
			continue
		var nums := f.get_line().split(" ")
		for k in 3:
			total[k] += int(nums[k])
		while not f.eof_reached():
			var l := f.get_line()
			if l != "":
				print(l)
	return total


## Paketleri bu surecte kosar: [dogrulama, hata, kalan paket].
func _run_sequential(paths: Array, lines: Variant = null) -> Array:
	var total_assertions := 0
	var total_failures := 0
	var failed_suites := 0
	var out := func(l: String) -> void:
		print(l)
		if lines != null:
			(lines as Array).append(l)

	for path in paths:
		# Derlenemeyen bir paket load() sonrasi null DONMEZ: kullanilamaz bir
		# GDScript doner. Bunu yakalamazsak paket sessizce atlanir.
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			out.call("  HATA   %-24s derlenemedi (yukarida parse hatasi var)" % String(path).get_file().get_basename())
			total_failures += 1
			failed_suites += 1
			continue

		var suite: TestCase = script.new()
		var started := Time.get_ticks_msec()
		suite.run()
		var elapsed := Time.get_ticks_msec() - started

		# Yarida kesilmis paket sessizce "gecti" gorunmemeli (bkz. TestCase).
		var missing := suite.missing_stages()
		for m in missing:
			suite.failures.append("asama tamamlanmadi: '%s' (calisma-zamani hatasi olabilir)" % m)

		total_assertions += suite.assertions
		total_failures += suite.failures.size()
		var mark := "gecti" if suite.failures.is_empty() else "KALDI"
		if not suite.failures.is_empty():
			failed_suites += 1
		out.call("  %-5s  %-24s %3d dogrulama  %6d ms" % [
			mark, String(path).get_file().get_basename(), suite.assertions, elapsed])
		for f in suite.failures:
			out.call("         - " + f)
	return [total_assertions, total_failures, failed_suites]
