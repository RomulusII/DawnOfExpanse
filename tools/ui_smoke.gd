extends SceneTree
## Sunum katmani duman testi (headless).
##
##   godot --headless --path . --script res://tools/ui_smoke.gd
##
## Ekran olmadan, [3] katmaninin [1] ile sozlesmesini dogrular:
## dugme -> insa -> GraphNode, ve GraphEdit baglanti istegi -> Sim kenari.
## Cikis kodu: 0 = gecti.

var main: Control
var failures: Array[String] = []
var checks := 0
var frame := 0


func _initialize() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	main = packed.instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 2:
		_drive()
	if frame < 5:
		return false
	_report()
	return true


func _drive() -> void:
	# 1) Insa: dugmeye basmak hem simulasyon dugumu hem gorsel dugum yaratmali.
	main._on_build_pressed("water_launch")
	main._on_build_pressed("electrolyzer")
	_check(main.sim.nodes.size() == 2, "insa eylemi simulasyon dugumu yaratmadi")
	_check(_graph_node_count() == 2, "insa eylemi GraphNode yaratmadi")

	# 2) Gecerli baglanti: sevkiyat (su cikisi) -> elektrolizor (su girisi)
	main._on_connection_request(&"n1", 0, &"n2", 0)
	_check(main.sim.edges.size() == 1, "gecerli baglanti kenar olusturmadi")
	_check(main._graph.get_connection_list().size() == 1, "kenar gorsel olarak cizilmedi")

	# 3) Ayni baglantiyi tekrar kurmak reddedilmeli
	main._on_connection_request(&"n1", 0, &"n2", 0)
	_check(main.sim.edges.size() == 1, "yinelenen baglanti kabul edildi")

	# 4) Uyusmayan kaynak reddedilmeli: elektrolizor H2 cikisi -> elektrolizor su girisi
	main._on_build_pressed("electrolyzer")
	main._on_connection_request(&"n2", 0, &"n3", 0)
	_check(main.sim.edges.size() == 1, "uyusmayan kaynak baglantisi kabul edildi")

	# 5) Kopartma hem simulasyondan hem gorunumden silmeli
	main._on_disconnection_request(&"n1", 0, &"n2", 0)
	_check(main.sim.edges.is_empty(), "kopartma kenari silmedi")
	_check(main._graph.get_connection_list().is_empty(), "kopartma gorsel baglantiyi silmedi")

	# 6) Her eylem replay'e tam olarak bir kez yazilmali (reddedilenler haric).
	#    build x3 + connect x1 + disconnect x1 = 5
	_check(main.replay.actions.size() == 5,
		"replay kaydi eylemlerle ortusmuyor: %d" % main.replay.actions.size())


func _graph_node_count() -> int:
	var count := 0
	for child in main._graph.get_children():
		if child is GraphNode:
			count += 1
	return count


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func _report() -> void:
	print("")
	print("Sunum katmani duman testi")
	print("-".repeat(50))
	if failures.is_empty():
		print("  gecti — %d dogrulama" % checks)
	else:
		for f in failures:
			print("  KALDI - " + f)
	print("")
	quit(1 if not failures.is_empty() else 0)
