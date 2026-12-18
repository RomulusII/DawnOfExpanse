extends SceneTree
## Headless test kosucusu.
##
##   godot --headless --path . --script res://tools/run_tests.gd
##
## Cikis kodu: 0 = tum testler gecti, 1 = en az bir hata.

const SUITES := [
	"res://tests/test_content.gd",
	"res://tests/test_core_purity.gd",
	"res://tests/test_conservation.gd",
	"res://tests/test_determinism.gd",
	"res://tests/test_slice_solution.gd",
	"res://tests/test_economy.gd",
	"res://tests/test_clone.gd",
	"res://tests/test_save.gd",
	"res://tests/test_nea.gd",
	"res://tests/test_work.gd",
	"res://tests/test_unlock.gd",
	"res://tests/test_science.gd",
	"res://tests/test_arm.gd",
	"res://tests/test_logistics.gd",
	"res://tests/test_buyer.gd",
	"res://tests/test_sizes.gd",
]


func _initialize() -> void:
	print("")
	print("Dawn of Expanse — test kosusu")
	print("=".repeat(60))

	var total_assertions := 0
	var total_failures := 0
	var failed_suites := 0

	for path in SUITES:
		# Derlenemeyen bir paket load() sonrasi null DONMEZ: kullanilamaz bir
		# GDScript doner. Bunu yakalamazsak paket sessizce atlanir.
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			print("  HATA   %-24s derlenemedi (yukarida parse hatasi var)" % path.get_file().get_basename())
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
		print("  %-5s  %-24s %3d dogrulama  %4d ms" % [
			mark, path.get_file().get_basename(), suite.assertions, elapsed])
		for f in suite.failures:
			print("         - " + f)

	print("=".repeat(60))
	print("%d dogrulama, %d hata, %d/%d paket gecti" % [
		total_assertions, total_failures, SUITES.size() - failed_suites, SUITES.size()])
	print("")
	quit(1 if total_failures > 0 else 0)
