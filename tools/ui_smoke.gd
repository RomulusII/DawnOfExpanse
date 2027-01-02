extends SceneTree
## Sunum katmani duman testi (headless).
##
##   godot --headless --path . --script res://tools/ui_smoke.gd
##
## Ekran olmadan, [3] katmaninin [1] ile sozlesmesini dogrular:
## tasarim modu -> taslak -> geri al/yinele -> iptal/kabul -> siparis -> insaat.
## Cikis kodu: 0 = gecti.

var main: Node
var failures: Array[String] = []
var checks := 0
var frame := 0


func _initialize() -> void:
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.persist = false    # gercek kayitlari ne okur ne yazar
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 2:
		main._auto_check.button_pressed = false    # taslak denemeleri elle yerlestirir
		_drive()
		_drag_setup()
	if frame == 4:
		_drag_check()
	if frame < 6:
		return false
	_check_no_readback()
	_report()
	return true


## Aglar bellekteki kopyalarindan birlestirilir (ModuleArt.CpuMesh): ekran
## kartindan geri okumak web'de oyunu dondurur. Yalniz motorun ilkel govdeleri
## okunur, onlar da birer kez.
func _check_no_readback() -> void:
	_check(ModuleArt.readbacks_built == 0, "kurulmus ag ekran kartindan geri okundu: %d kez" % ModuleArt.readbacks_built)
	_check(ModuleArt.readbacks_prim > 0 and ModuleArt.readbacks_prim <= ModuleArt._prims.size(),
		"ilkel govde birden cok okundu: %d okuma, %d govde" % [ModuleArt.readbacks_prim, ModuleArt._prims.size()])


## Web'de sistem fontu yoktur: arayuz metnindeki her karakter UI fontunda
## (yerlesik + DejaVu yedegi) bulunmali, yoksa ekranda kutu gorunur.
func _check_glyphs() -> void:
	var font: Font = main._ui.theme.default_font
	var src := FileAccess.get_file_as_string("res://game/main.gd") 		+ FileAccess.get_file_as_string("res://game/map_view.gd")
	var missing := {}
	for i in src.length():
		var c := src.unicode_at(i)
		if c > 0x7F and not font.has_char(c):
			missing[String.chr(c)] = true
	_check(missing.is_empty(), "UI fontunda olmayan karakterler: %s" % " ".join(missing.keys()))


## Palet gruplari: kok disindaki her modul tam bir grupta ve kendi sembolu
## var; grup menusu acilir, secim araci degistirir ve menuyu kapatir.
func _check_palette() -> void:
	var seen := {}
	for gid in main._group_members.keys():
		for mid in main._group_members[gid]:
			_check(not seen.has(mid), "%s birden fazla grupta" % mid)
			seen[mid] = true
			_check(main.MODULE_SYMBOLS.has(main.content.base_of(mid)), "%s icin sembol yok" % mid)
	for mid in main.content.module_order:
		if not main.content.get_module(mid).is_root and not main.content.get_module(mid).outpost_root:
			_check(seen.has(mid), "%s hicbir grupta degil" % mid)
	main._toggle_group_menu("energy")
	_check(main._open_group == "energy" and main._menu_shade.visible, "enerji menusu acilmadi")
	main._pick_module("radiator")
	_check(main._tool == "radiator", "menuden secim araci degistirmedi")
	_check(main._open_group == "" and not main._menu_shade.visible, "secimden sonra menu acik kaldi")
	_check((main._group_buttons["energy"] as Button).button_pressed, "secili grubun dugmesi basili degil")
	main._toggle_group_menu("build")
	_check(_count("docking") == "(1)", "dok sayisi (1) degil: %s" % _count("docking"))
	_check(_count("truss") == "", "olmayan omurga icin sayi yazildi: %s" % _count("truss"))
	main._toggle_group_menu("storage")
	main._set_tool("remove")
	_check(main._open_group == "", "Sok secilince menu acik kaldi")


## Ana menu: acilista acik; kosu yokken yalnizca "Yeni oyun". Yeni oyun
## menuyu kapatir; "Ana menu" oyunu durdurup geri acar ve "Devam et" sunar.
func _check_main_menu() -> void:
	_check(main._main_menu.visible, "acilista ana menu acik degil")
	var msc := main._menu_center as ScrollContainer
	_check(msc != null and msc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and msc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED, "ana menu dikey kaydirilamiyor")
	_check(not main._continue_button.visible, "kosu yokken Devam et gorunuyor")
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	_check(version != "" and main._version_label.text.begins_with("Sürüm " + version),
		"ana menude surum yazmiyor: '%s'" % main._version_label.text)
	_check(main._update_button != null and main._update_button.get_index() == main._continue_button.get_index() - 1,
		"guncelleme dugmesi Devam et'in ustunde degil")
	_check(main.update_verdict(192, 192, true).begins_with("Güncel") and main.update_verdict(192, 193, true).begins_with("Yeni sürüm")
		and main.update_verdict(0, 193, false).contains("193") and main.update_verdict(5, 0, true).contains("okunamadı"),
		"guncelleme karari yanlis")
	main._on_new_game_pressed()
	_check(main._main_menu.visible and main._start_box.visible and not main._menu_box.visible,
		"Yeni oyun baslangic secimini acmadi")
	_check(_button_with(main._start_box, "Normal") != null and _button_with(main._start_box, "Kolay") != null
		and _button_with(main._start_box, "Zor") != null, "baslangic secimi dugmeleri eksik")
	main._on_start_chosen(main.content.scenario.base_start)
	_check(not main._main_menu.visible and not main._confirm.visible, "baslangic secimi menuyu kapatmadi")
	_check(main.replay.start_id == main.content.scenario.base_start, "replay baslangici kaydetmedi")
	main._on_speed_selected(2)
	main._on_main_menu_pressed()
	_check(main._main_menu.visible and main._speed == 0, "Ana menu oyunu durdurup acilmadi")
	_check(main._continue_button.visible, "kosu varken Devam et yok")
	# Tam ekran dugmesi yalniz tarayicida; yazisi pencere kipine uyar.
	_check(main._fullscreen_button != null and main._fullscreen_button.visible == OS.has_feature("web"),
		"tam ekran dugmesi yalniz web'de gorunmeli")
	_check(main._fullscreen_button.text == ("Tam ekrandan çık" if main._is_fullscreen() else "Tam ekran"),
		"tam ekran yazisi pencere kipine uymuyor: '%s'" % main._fullscreen_button.text)
	main._on_new_game_pressed()
	_check(not main._confirm.visible, "secim yapilmadan Yeni oyun sordu")
	main._on_start_chosen("normal")
	_check(main._confirm.visible, "kosu varken Yeni oyun sormadi")
	main._close_confirm()
	main._on_continue_pressed()
	_check(not main._main_menu.visible, "Devam et menuyu kapatmadi")


## Bilgi kutusu tek satira iner: govde gizli, kutu daralir, baslik kuculur.
func _check_info_box() -> void:
	main._ib_toggle.pressed.emit()
	_check(not main.ib_open and not main._ib_body.visible and not main._details_button.is_visible_in_tree(),
		"bilgi kutusu kapanmadi")
	_check(main._stats_panel.custom_minimum_size.x == 0.0, "kapali bilgi kutusu daralmadi")
	_check(main._title.text.begins_with("Şafak ") and main._title.icon != null, "baslik ya da simge yok: " + main._title.text)
	# Kapali kutuda kredi adin yaninda; dokununca kasa. Baska satir yok.
	main._refresh()
	_check(not main._stalled_line.is_visible_in_tree() and not main._build_box.is_visible_in_tree()
		and not main._power.is_visible_in_tree(), "kapali kutuda kredi disinda satir gorunuyor")
	_check(main._head_credits.is_visible_in_tree() and main._head_credits.text == main._credits.text
		and main._credits.text.ends_with("₢ ›"), "kapali kutuda kredi yok: '%s' / '%s'" % [main._head_credits.text, main._credits.text])
	# Borcta: tek ₢ isareti, kapali kutuda faizsiz kisa yazi.
	var keep_credits: int = main.sim.credits
	main.sim.credits = -1234567
	main._refresh()
	_check(main._credits.text.count("₢") == 1 and main._credits.text.contains("faiz"), "borc satiri bozuk: " + main._credits.text)
	_check(main._head_credits.text.count("₢") == 1 and not main._head_credits.text.contains("faiz")
		and main._head_credits.text.begins_with("-"), "kapali kutuda borc bozuk: " + main._head_credits.text)
	main.sim.credits = keep_credits
	main._refresh()
	_tap(main._head_credits)
	_check(main._info.visible and main._info_tab == "kasa", "kapali kutuda krediye dokununca kasa acilmadi")
	main._close_info()
	main._ib_toggle.pressed.emit()
	_check(main.ib_open and main._ib_body.visible and main._details_button.is_visible_in_tree()
		and main._stats_panel.custom_minimum_size.x > 0.0, "bilgi kutusu acilmadi")
	_check(not main._head_credits.visible, "acik kutuda basliktaki kredi gorunuyor")
	_check(main._map_button.icon != null and main._map_button.text == "", "alt cubuk simgesiz")
	# Uyari kutusu: yeni oyunda kirmizi uyari var; -/+ ile kuculur.
	main._refresh()
	main._sync_warn(0.1)
	_check(main._warn_panel.visible and not main._warn_bad and main._status.get_child_count() > 0,
		"uyari kutusu gorunmuyor ya da sari degil: " + main._status_text)
	var plain: Color = main._warn_style.bg_color
	var yellow: Color = main._warn_btn_style.bg_color
	main._set_status_chips([["⬇ Deneme", true, "", Callable()]])
	main._sync_warn(0.3)
	_check(main._warn_bad and main._warn_btn_style.bg_color != yellow
		and main._warn_btn_style.bg_color.r > main._warn_btn_style.bg_color.g, "kirmizi uyari -/+ dugmesini kirmizi yapmadi")
	_check(main._warn_style.bg_color == plain, "uyari kutusunun zemini renklendi")
	# Acikken yanip sonmez; kapaliyken yalniz + dugmesi yanip soner.
	var c0: Color = main._warn_btn_style.bg_color
	main._sync_warn(0.3)
	_check(main._warn_btn_style.bg_color == c0, "acik uyari kutusu yanip soniyor")
	main._warn_toggle.pressed.emit()
	main._sync_warn(0.3)
	var b0: Color = main._warn_btn_style.bg_color
	main._sync_warn(0.3)
	var pst := main._warn_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_check(main._warn_btn_style.bg_color != b0 and pst.bg_color.a == 0.0 and pst.border_color.a == 0.0,
		"kapali uyari kutusunda + yanip sonmuyor ya da zemin gorunuyor")
	main._warn_toggle.pressed.emit()
	main._set_status_chips([])
	main._sync_warn(0.1)
	_check(not main._warn_panel.visible, "uyari yokken kutu gorunuyor")
	main._status_sig = ""
	main._refresh()
	_check(not main._station_body.is_ancestor_of(main._status), "uyarilar hala bilgi kutusunda")
	main._warn_toggle.pressed.emit()
	_check(not main.warn_open and not main._status.visible and main._warn_panel.custom_minimum_size.x == 0.0,
		"uyari kutusu kuculmedi")
	main._warn_toggle.pressed.emit()
	_check(main.warn_open and main._status.visible, "uyari kutusu acilmadi")


## Zorluk: her baslangicin parasi ve esnek hesabi. Rehber: karsilama, eksik
## itici icin irtifa satiri -> Yorunge sekmesi -> "+ İtici"; kurunca malzeme
## adimi, sonra otomatik siparis (Depo sekmesi -> anahtar), sonra siradaki eksik.
func _check_tutorial() -> void:
	main._after_launch("easy")
	_check(main.sim.credits == 400000 and main.sim.credit_limit() == 2000000,
		"kolay baslangic parasi/esnek hesabi: %d / %d" % [main.sim.credits, main.sim.credit_limit()])
	main.tutorial = true
	main._after_launch("hard")
	_check(main.sim.credits == main.content.scenario.start_credits and main.sim.credit_limit() == main.content.scenario.credit_limit,
		"zor baslangic senaryonun parasiyla baslamadi")
	var tut = main._tutorial
	_check(tut.phase == "intro", "yeni oyunda rehber karsilamadi")
	var s: Array = tut._current()
	_check(s[2] == null and String(s[3]).begins_with("Başla"), "karsilama balonu: '%s'" % s[3])
	(s[4] as Callable).call()
	s = tut._current()
	_check(tut.goal == "thruster" and s[2] == main._clock, "ilk eksik itici degil ya da irtifa satiri isaretli degil: %s" % tut.goal)
	main._open_info("enerji")
	s = tut._current()
	_check(s[2] == main._info_tab_buttons["yorunge"], "rehber Yorunge sekmesini isaretlemedi")
	main._show_info_tab("yorunge")
	s = tut._current()
	_check(s[2] is Button and (s[2] as Button).text == "+", "rehber itici satirindaki + dugmesini isaretlemedi")
	(s[2] as Button).pressed.emit()
	s = tut._current()
	_check(main.design and s[2] == main._palette_buttons["thruster"], "rehber menudeki iticiyi isaretlemedi")
	main.auto_place = true
	(s[2] as Button).pressed.emit()
	main.auto_place = false
	s = tut._current()
	_check(s[2] == main._accept_button, "rehber onay dugmesini isaretlemedi: %s" % s[1])
	(s[2] as Button).pressed.emit()
	_check(main._info.visible and main._info_tab == "yorunge", "onaydan sonra Yorunge sayfasina donulmedi")
	s = tut._current()
	_check(tut.phase == "after" and String(s[3]).begins_with("Devam"), "kurunca malzeme adimina gecilmedi")
	tut.auto_taught = false
	(s[4] as Callable).call()
	s = tut._current()
	_check(tut.phase == "auto" and s[2] == main._info_tab_buttons["depo"], "otomatik siparis adimi Depo sekmesini gostermedi")
	main._show_info_tab("depo")
	s = tut._current()
	_check(s[2] == main._auto_comp_button, "otomatik siparis anahtari isaretli degil")
	(s[4] as Callable).call()
	tut._current()
	_check(tut.auto_taught and tut.phase == "find" and tut.goal == "solar", "siradaki eksik panel degil: %s %s" % [tut.phase, tut.goal])
	# Balon, pencere acikken gorunur; ana menude gizli.
	tut._process(0.016)
	_check(tut.visible and tut._reason.text != "", "rehber balonu gorunmuyor")
	main._close_info()
	main._open_main_menu()
	tut._process(0.016)
	_check(not tut.visible, "ana menude rehber balonu gorunuyor")
	main._on_continue_pressed()
	# Robot Istasyonu: Bilim > akordeon > "+ Robotlar"; rehber Bilim'de gorunur.
	main._close_science()
	main._set_work_fold(false)
	tut.phase = "find"
	tut.goal = "robot_station"
	s = tut._current()
	_check(s[2] == main._sci_button, "robot istasyonu icin Bilim dugmesi isaretli degil")
	main._open_science_tab("A")
	s = tut._current()
	_check(s[2] == main._sci_work["fold"], "akordeon isaretli degil")
	main._set_work_fold(true)
	s = tut._current()
	var rb: Button = null
	for e in main._sci_work["rows"]:
		if String(e[1]) == "robot_station":
			rb = e[2]
	_check(rb != null and s[2] == rb, "+ Robotlar isaretli degil")
	tut._process(0.016)
	_check(tut.visible, "rehber Bilim ekraninda gizli")
	main._close_science()
	main._set_work_fold(false)
	tut.finish()
	_check(not main.tutorial and not tut.visible, "Eğitimi bitir rehberi kapatmadi")
	for c in main._tut_checks:
		_check(not (c as CheckBox).button_pressed, "rehber kapaninca anahtar acik kaldi")


## Harita (docs/09 §4): acilir, istasyon cubugunu gizler; Dunya seviyesinde
## Ay yok, kontrati dugmeyle yapilir, sonra Ay seviyesi acilir ve su siparisi
## en ucuz hatta (Ay) gecer. Spektroskopi I'den sonra asteroit aranir; bulununca
## asteroit kusagi ve Gunes sistemi seviyeleri acilir.
func _map_button_named(prefix: String) -> Button:
	main._refresh_map()
	for b in main._map_extra.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(prefix):
			return b
	return null


func _map_mouse(p: Vector2, down: bool) -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = down
	mb.position = p
	main._map._gui_input(mb)


func _map_drag(from: Vector2, by: Vector2) -> void:
	_map_mouse(from, true)
	var mv := InputEventMouseMotion.new()
	mv.position = from + by
	mv.relative = by
	main._map._gui_input(mv)
	_map_mouse(from + by, false)


## Safak ekrani ile harita ayni gogu gosterir: Gunes iki ekranda da ayni
## yildizlarin onunde; yildizlar yil boyunca kayar. Hesap bilinen tarihlerle.
func _check_one_sky() -> void:
	for d: Array in [["2026-03-20", 0.0], ["2026-06-21", 23.4], ["2026-12-21", -23.4]]:
		var s := Ephem.star_basis() * Ephem.sun_dir(Ephem.jd_of(d[0]) + 0.5)
		_check(absf(rad_to_deg(asin(s.y)) - float(d[1])) < 0.6, "%s: Gunes'in deklinasyonu yanlis: %.1f" % [d[0], rad_to_deg(asin(s.y))])
	var mp: MapView = main._map
	mp._solve()
	main.view.set_sky(Ephem.sun_dir(mp.shown_jd()), Ephem.moon_km(mp.shown_jd()))
	main.view._turn_sky(10.0)
	var turn: Basis = main.view._earth_mat.get_shader_parameter("star_turn")
	var here: Vector3 = turn * (main.view._earth_mat.get_shader_parameter("sun_dir") as Vector3)
	_check(here.distance_to(Ephem.star_basis() * mp._sun_v) < 0.001, "Gunes iki ekranda farkli yildizlarin onunde")
	# Titreme: Dunya merkezdeyken yeri tam sifirdir; Gunes'in uzakligi karismaz.
	mp.set_level(MapView.Level.EARTH)
	mp._solve()
	_check(mp._near(Vector3.ZERO) == Vector3.ZERO, "Dunya merkezde degil")
	mp.set_level(MapView.Level.MOON)


func _check_map() -> void:
	main._open_map()
	main._refresh()
	_check(main.map_open and main._map.visible and not main._view_bar.visible, "harita acilmadi")
	_check(main._map_level == MapView.Level.EARTH and main._map_levels().size() == 4, "baslangicta harita Dunya seviyesinde degil ya da seviyeler kapali")
	_check(main._map.shown("station") and main._map._nodes.has("moon") and String(main._map._nodes["moon"]["state"]) != "open",
		"kontratsiz Ay haritada yok ya da acik gorunuyor")
	_check(main._map.node_at(main._map.node_rect("station")[0]) == "station", "istasyona dokunus istasyonu bulmadi")
	_check(main._map_zoom_bar.visible and main._map.levels.size() == 4, "yakinlik cubugu yok ya da seviyeler kapali")
	_check(_map_button_named("Ay kontratı") == null, "pencere kapaliyken Ay kontrati dugmesi var")
	var moon: ContentDb.SupplierDef = main.content.get_supplier("moon")
	main.sim.tick = moon.opens_tick
	main._refresh()
	_check(main.has_badge(main._map_button), "pencere acilinca Harita dugmesi isaretlenmedi")
	var mb := _map_button_named("Ay kontratı")
	_check(mb != null and not mb.disabled, "pencere acikken Ay kontrati dugmesi yok")
	if mb != null:
		mb.pressed.emit()
	_check(main._confirm.visible, "Ay kontrati onay sormadi")
	main._on_confirm_ok()
	main._refresh()
	_check(main.sim.is_supplier_open("moon"), "kontrat hatti acmadi")
	_check(main._map_level == MapView.Level.MOON and main._map.shown("moon"), "kontrattan sonra harita Ay'a uzaklasmadi")
	_check(main._map.node_at(main._map.node_rect("moon")[0]) == "moon", "Ay'a dokunus Ay'i bulmadi")
	# Ay'a dokununca buyuk Ay acilir (oyun tarihindeki evre); ona dokunmak kapatir.
	main._on_map_node("moon")
	_check(main._map._u_goal < main._map._moon_idx() and main._map._root != null, "Ay'a dokununca Ay'a yakinlasma baslamadi")
	for k in 120:
		main._map._process(0.05)
	_check(absf(main._map._mz - 1.0) < 0.01 and main._map.moon_big(), "Ay odagi tamamlanmadi: %.2f" % main._map._mz)
	_check(main._map._moon_cap.visible and main._map._moon_cap.text.contains("aydınlık"), "Ay evresi yazisi yok")
	var rad0 := float(main._map.node_rect("moon")[1])
	# Teker: daha yakina (Ay buyur), sonra geri.
	var wh := InputEventMouseButton.new()
	wh.button_index = MOUSE_BUTTON_WHEEL_UP
	wh.pressed = true
	main._map._gui_input(wh)
	for k in 60:
		main._map._process(0.05)
	_check(float(main._map.node_rect("moon")[1]) > rad0 * 1.1, "Ay odaginda daha yakina gidilmedi")
	_check(main._map.level == MapView.Level.MOON, "Ay odaginda seviye kaydi")
	# Surukleme kamerayi Ay'in cevresinde dondurur; Ay ekranda yerinde kalir.
	var at0: Vector2 = main._map.node_rect("moon")[0]
	var yaw0: float = main._map.yaw
	_map_drag(Vector2(400, 400), Vector2(-80, 30))
	_check(absf(main._map.yaw - yaw0) > 0.3, "surukleme Ay'in cevresinde dondurmedi")
	_check((main._map.node_rect("moon")[0] as Vector2).distance_to(at0) < 1.0, "bakis donunce Ay yerinden kaydi")
	# Gercek tarih dugmesi: tarih ve bakis 2 sn'de gecer, kullanici donusu sifirlanir.
	_check(main._map._btn_date.visible and main._map._btn_view.visible, "buyuk Ay'da gorunum/tarih dugmeleri yok")
	main._map._btn_date.pressed.emit()
	for i in 50:
		main._map._process(0.05)
	_check(main._map._date_k == 1.0 and main._map._view_k == 0.0, "gercek tarihe gecilmedi ya da bakis da degisti")
	_check(absf(main._map.shown_jd() - Ephem.real_jd()) < 0.01, "gosterilen tarih bugun degil")
	main._map._btn_view.pressed.emit()
	for i in 50:
		main._map._process(0.05)
	_check(main._map._view_k == 1.0 and main._map._date_k == 1.0 and main._map._bas.z.dot(-(main._map._moon as Vector3).normalized()) > 0.999,
		"Dunya'dan bakisa gecilmedi")
	_check(main._map._moon_cap.text.begins_with("Bugün"), "gercek tarihte evre yazisi bugunu gostermiyor")
	_check(main._map._btn_date.text == "Gerçek tarih" and main._map._btn_date.button_pressed
		and main._map._btn_view.text == "Dünyadan görünüm" and main._map._btn_view.button_pressed,
		"gorunum/tarih dugmeleri secili degil ya da yazisi degisti")
	main._map._btn_date.pressed.emit()
	main._map._btn_view.pressed.emit()
	for i in 50:
		main._map._process(0.05)
	_check(main._map._date_k == 0.0 and main._map._view_k == 0.0, "oyun tarihine/ustten bakisa donulmedi")
	# En yakin: kamera ufukta; surukleme yuzeyin ustunde gezdirir.
	main._map.set_u(main._map._moon_idx() - MapView.MZ_MAX / MapView.MZ_K)
	_check(main._map._moon_q() > 0.99 and main._map.moon_big(), "Ay'in ufkuna yakinlasilmadi")
	main._map._solve()
	_check(main._map._d > Ephem.MOON_KM / Ephem.AU_KM * 1.02, "kamera Ay'in icine girdi")
	var yaw1: float = main._map.yaw
	_map_drag(Vector2(400, 400), Vector2(120, -20))
	_check(main._map.yaw != yaw1, "yakin Ay gorunumunde surukleme gezdirmedi")
	main._map.set_u(main._map._moon_idx() - 1.15 / MapView.MZ_K)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = main._map.node_rect("moon")[0]
	ev.pressed = true
	main._map._gui_input(ev)
	ev = ev.duplicate()
	ev.pressed = false
	main._map._gui_input(ev)
	for k in 120:
		main._map._process(0.05)
	_check(main._map._mz == 0.0 and not main._map.moon_big() and main._map._moon_shut, "buyuk Ay'a dokununca haritaya donulmedi")
	_check(main._map._btn_date.visible and not main._map._btn_view.visible, "Ay disinda tarih dugmesi yok ya da Dunya'dan gorunum kaldi")
	# Gercek tarih yalnizca goruntu: oyun saati ve sim degismez; istasyon secilince doner.
	main._map_selected = ""
	main._refresh_map()
	var tick0: int = main.sim.tick
	var jd0: float = main._map.jd_now()
	main._map._btn_date.pressed.emit()
	for i in 50:
		main._map._process(0.05)
	_check(main._map._date_k == 1.0 and main.sim.tick == tick0 and main._map.jd_now() == jd0, "gercek tarih oyunu etkiledi")
	_check(main._map_title.text.ends_with("bugün, " + MapView.real_date_text()), "bilgi kutusu gercek tarihi yazmiyor: " + main._map_title.text)
	main._map.set_state(main._map._nodes, main._map._edges, "station")
	_check(main._map._date_k == 0.0 and main._map._date_goal == 0.0, "istasyona gecince oyun tarihine donulmedi")
	main._map_selected = ""
	main._refresh_map()
	_check(main._map_title.text.ends_with(main._game_date()), "bilgi kutusu oyun tarihine donmedi")
	main._map_selected = ""
	main._refresh_map()
	# Bilinen evreler: 2030-01-04 yeni ay, 2030-01-19 dolunay (+-1 gun).
	var pn: Dictionary = Ephem.moon_phase(Ephem.jd_of("2030-01-04"))
	var pf: Dictionary = Ephem.moon_phase(Ephem.jd_of("2030-01-19"))
	_check(float(pn["illum"]) < 0.05, "yeni ayda aydinlik: %.2f" % float(pn["illum"]))
	_check(float(pf["illum"]) > 0.95, "dolunayda aydinlik: %.2f" % float(pf["illum"]))
	_check(is_equal_approx(main._map_slider.max_value, 3.0) and is_equal_approx(main._map_slider.value, 2.0),
		"Ay seviyesinde yakinlik cubugu yanlis")
	main._map_zoom(-1)
	_check(main._map_level == MapView.Level.EARTH, "yakinlas Dunya'ya donmedi")
	# Teker: dort tikta bir seviye; ara kademede durur, istasyon yerinde kalir.
	var mp: MapView = main._map
	var st0: Vector2 = mp.node_rect("earth")[0]
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = st0 + Vector2(300, 120)    # farenin yeri onemsiz
	mp._gui_input(wheel)
	_check(is_equal_approx(mp.zoom, 0.0), "teker hedefe adim adim gitmedi (aninda atladi)")
	for k in 12:
		mp._process(0.02)
	_check(mp.level == MapView.Level.EARTH and is_equal_approx(mp.zoom, 0.25), "teker ara kademede durmadi")
	for k in 3:
		mp._gui_input(wheel)
	for k in 30:
		mp._process(0.02)
	_check(mp.level == MapView.Level.MOON and main._map_level == MapView.Level.MOON, "dort tik bir seviye degil")
	_check(mp.node_rect("earth")[0].distance_to(st0) < 2.0, "seviye degisince Dunya yerinden kaydi")
	# K: seviyenin merkezine doner.
	mp.pan = Vector2(120, -40)
	mp.yaw = 1.0
	main._on_compass()
	for k in 60:
		mp._process(0.05)
	_check(mp.pan == Vector2.ZERO and mp.yaw == 0.0 and mp.pitch == MapView.PITCH_HOME, "K haritayi merkezlemedi")
	_check_one_sky()
	main._map_zoom(1)
	_check(main._supplier_for(["water"]) == "moon", "su en ucuz acik hattan (Ay) alinmiyor")
	_check(main._block_supplier() == "earth", "yapi taslari Dunya'dan alinmiyor")

	# Asteroit taramasi: Spektroskopi I ister; harita Kesif sekmesine yonlendirir;
	# gozlemevi bulunca kusak seviyesi.
	_check(_map_button_named("Asteroit taraması") == null, "spektroskopisiz tarama dugmesi var")
	main.sim.research["kes_spec_water"] = 1
	var sb := _map_button_named("Asteroit taraması")
	_check(sb != null, "spektroskopiden sonra tarama dugmesi yok")
	_check(main.sim.asteroid_search_blocker() == "none" and main._sci_scan_text().begins_with("Gözlemevi yok"),
		"Kesif gozlemevi olmadigini soylemiyor")
	var obs := _place_built_main("observatory")
	_check(obs != null, "gozlemevi konamadi")
	if main.sim.observatory_count() == 0:
		_place_built_main("robot_station")
		main.sim.robots_built = 4
	_check(main._sci_scan_text().begins_with("Sıradaki aday aranıyor") and main._sci_obs_text().contains("Gözlemevi: 1"),
		"Kesif taramayi ya da gozlemevi sayisini gostermiyor")
	main._open_inspector(obs.id)
	_check(_button_with(main._inspect_actions, "Keşif") != null, "gozlemevi denetcisinde Kesif dugmesi yok")
	main._close_inspector()
	main._open_map()
	var guard := 0
	while not main.sim.asteroids_known() and guard < 20000:
		main.sim.step()
		guard += 1
	main._refresh()
	_check(main.sim.asteroids_known() and main._map_level == MapView.Level.BELT, "ilk aday bulununca harita kusaga gecmedi")
	_check(main.sim.visible_targets().size() == 1, "tarama adaylari tek tek bulmuyor")
	main.sim.asteroids_found = true    # gerisi icin hepsi gorunsun
	main._map_key = ""
	main._refresh()
	var t0: ContentDb.NeaTarget = main.sim.visible_targets()[0]
	_check(main._map.shown(t0.id) and main._map.node_at(main._map.node_rect(t0.id)[0]) == t0.id, "kusakta adaya dokunulamadi")
	_check(main._map.node_at(main._map.node_rect("earth")[0]) == "earth", "kusakta Dunya simgesine dokunulamadi")
	# Gercek fare olaylari: surukleme kaydirir ve secmez; dokunus (bas-birak) secer.
	# Yakinlik bastan sona: Dunya ve adaylar ekranda sicramaz.
	main._map.apply_zoom(0.0)
	var prev_e: Vector2 = main._map.node_rect("earth")[0]
	var worst := 0.0
	var worst_b := 0.0
	var prev_b := Vector2.ZERO
	var zz := 0.0
	while zz <= main._map.levels.size() - 1.0:
		main._map.apply_zoom(zz)
		var pe: Vector2 = main._map.node_rect("earth")[0]
		worst = maxf(worst, pe.distance_to(prev_e))
		prev_e = pe
		if zz >= 2.0:    # kusak -> Gunes sistemi: kusaktaki nokta da sicramaz
			var pb: Vector2 = main._map.helio_to_screen(Vector3(2.7, 0.0, 0.0))
			if zz >= 2.01:
				worst_b = maxf(worst_b, pb.distance_to(prev_b))
			prev_b = pb
		zz += 0.01
	_check(worst < 30.0, "yakinlik degisirken Dunya sicradi: %.0f px" % worst)
	_check(worst_b < 12.0, "kusak -> Gunes sistemi gecisinde kusak sicradi: %.0f px" % worst_b)
	main._map.set_level(MapView.Level.BELT)
	var tp: Vector2 = main._map.node_rect(t0.id)[0]
	var yaw2: float = main._map.yaw
	_map_drag(tp, Vector2(60, 0))
	_check(main._map.yaw != yaw2 and main._map.pan == Vector2.ZERO and main._map_selected != t0.id, "surukleme bakisi cevirmedi ya da secti")
	# Iki parmak / sag tus kaydirir.
	var rm := InputEventMouseMotion.new()
	rm.button_mask = MOUSE_BUTTON_MASK_RIGHT
	rm.relative = Vector2(60, 0)
	main._map._gui_input(rm)
	_check(main._map.pan == Vector2(60, 0), "sag tus haritayi kaydirmadi")
	tp = main._map.node_rect(t0.id)[0]
	_map_mouse(tp, true)
	_map_mouse(tp, false)
	_check(main._map_selected == t0.id, "dokunus adayi secmedi")
	main._map.center_home()
	main._map.pan = Vector2.ZERO
	main._map_zoom(1)
	_check(main._map_level == MapView.Level.SYSTEM and not main._map.shown(t0.id), "Gunes sistemi seviyesi yanlis")
	main._map_level = MapView.Level.EARTH
	main._on_map_node("station")
	_check(not main.map_open and main._view_bar.visible, "istasyona dokununca harita kapanmadi")


## Liman kilitlenince iade dugmesi cikar; onaylaninca kargo gider, kilit acilir.
func _check_return() -> void:
	main._refresh()
	_check(not main._return_button.visible, "liman acikken iade dugmesi gorunuyor")
	_check(main.sim.apply_action({ "type": "order", "supplier": "earth",
		"items": { "water": 100000 } }), "kilit denemesi icin siparis verilemedi")
	for _i in main.content.get_supplier("earth").transit_ticks + main.content.scenario.capsule_dock_ticks + 2:
		main.sim.step()
	main._refresh()
	_check(main.sim.port_locked and main._return_button.visible, "kilitli limanda iade dugmesi yok")
	var before: int = main.sim.credits
	var refund: int = main.sim.return_refund(main.sim.stuck_order().id)
	main._on_return_pressed()
	_check(main._confirm.visible, "iade onay sormadi")
	main._on_confirm_ok()
	_check(main.sim.credits == before + refund and main.sim.orders.is_empty(), "iade yapilmadi")
	main.sim.step()
	main._refresh()
	_check(not main.sim.port_locked and not main._return_button.visible, "iadeden sonra kilit ya da dugme kaldi")



## Insaat penceresi: robot/insan satirlari; yer yoksa ipucu, dokununca
## bilgi penceresi kurma dugmesinde acilir.
func _check_work_rows() -> void:
	var sim: Sim = main.sim
	main._open_builds()
	var v: Dictionary = {}
	for wv in main._work_views:
		if (main._builds as Control).is_ancestor_of(wv["root"]):
			v = wv
	main._set_work_fold(false)
	_check((v["toggle"] as Button).text == "+" and (v["root"] as Control).find_children("*", "Button", true, false).filter(
		func(b: Node) -> bool: return (b as Button).is_visible_in_tree()).size() == 2, "insaatta kapali is gucu tek satir degil")
	main._set_work_fold(true)
	_check((v["robot"] as Label).text.contains("Robot") and (v["crew"] as Label).text.contains("İnsan"),
		"insaat penceresinde is gucu satiri yok")
	# Imalat sekmesinde yasam/robot istasyonu yok; Yorunge ve Bilim'de is gucu var.
	for e in main._prod_rows:
		_check(not main.WORK_MODS.has(main.content.get_module(String(e[1])).base_id()), "imalatta is gucu modulu: " + String(e[1]))
	_check(main._work_views.size() == 2, "is gucu bolumu sayisi %d" % main._work_views.size())
	if sim.crew_capacity() == 0:
		var h: Button = v["chint"]
		_check(h.visible and h.text.contains("Yaşam Birimi"), "yasam birimi ipucu yok: " + h.text)
		_check((v["cbtn"][1] as Button).disabled, "yer yokken ekip getirilebiliyor")
		h.pressed.emit()
		var ok := false
		for e in v["rows"]:
			if e[2] == main._zoom_target and String(e[1]) == "habitat":
				ok = (e[2] as Control).is_visible_in_tree()
		_check(ok, "ipucu yasam birimi dugmesine gitmedi")
	main._close_builds()
	# Bilim ekraninda is gucu iki sekmede de durur.
	main._open_science()
	main._set_sci_tab("K")
	_check((main._sci_work["root"] as Control).visible, "kesif sekmesinde is gucu yok")
	main._set_sci_tab("A")
	_check((main._sci_work["root"] as Control).visible, "arastirma sekmesinde is gucu yok")
	var yv: Dictionary = main._sci_work
	main._set_work_fold(false)
	var yf: Button = yv["fold"]
	var yt: Button = yv["toggle"]
	_check(yf.is_visible_in_tree() and yt.text == "+" and yf.text.contains("robot") and yf.text.contains("insan"),
		"bilim/yorunge sekmesinde is gucu ozeti yok: %s" % yf.text)
	_check(not (yv["body"] as Control).is_visible_in_tree(), "kapali is gucunde dugme gorunuyor")
	_check(not main._share_box.is_visible_in_tree(), "kapali is gucunde cubuk gorunuyor")
	yt.pressed.emit()
	_check(main._share_box.is_visible_in_tree(), "yorungede is gucu cubugu yok")
	# Yer yoksa kutu dugmesi sari, yasam destegi yoksa kirmizi.
	var full: bool = sim.robots_built + sim.robots_queued >= sim.robot_slots() or sim.crew + sim.crew_on_way() >= sim.crew_capacity()
	_check(int(yt.get_meta("lv")) == (1 if full else 0), "is gucu uyari rengi yanlis: %d" % int(yt.get_meta("lv")))
	_check(yt.text == "−" and (yv["crew"] as Label).is_visible_in_tree()
		and (yv["crew"] as Label).text.contains("İnsan"), "is gucu acilmadi")
	var hb: Button = null
	for e in yv["rows"]:
		if String(e[1]) == "habitat":
			hb = e[2]
	_check(hb != null and hb.is_visible_in_tree(), "yorunge akordeonunda yasam birimi yok")
	main._close_science()
	main._set_work_fold(false)
	# Robot sokme: uretilmis robot yapi taslarini geri verir.
	sim.robots_built = 1
	var before := sim.amount_of("mech")
	_check(sim.apply_action({ "type": "scrap_robot" }), "robot sokulemedi")
	_check(sim.robots_built == 0 and sim.amount_of("mech") > before, "sokulen robot geri donmedi")
	_check(not sim.apply_action({ "type": "scrap_robot" }), "olmayan robot sokuldu")


## Asteroit hatti (docs/10): kizakta gemi, haritadan aday, istasyon gecisi,
## asteroitte tasarim (yalnizca orada kurulabilen moduller).
## Kilitler (docs/13): tek adim uzaktaki kizak soluk, daha uzaktaki rafineri
## gizli; soluk kizaga dokunmak lisansi sorar, onay lisansi alir ve acar.
func _check_unlocks() -> void:
	var sim: Sim = main.sim
	# Uretim sayfasinda lisansi eksik kizagin "+"si: menude isaretli, dokununca lisansi sorar.
	main._open_info("uretim")
	main._build_open("slipway")
	_check(main.design and main._mark_frame.get_parent() == main._palette_buttons["slipway"], "kizak menude isaretli degil")
	(main._palette_buttons["slipway"] as Button).pressed.emit()
	_check(main._confirm.visible, "lisanssiz kizak onay sormadi")
	main._close_confirm()
	main._return_to = {}
	var slip := main._palette_buttons["slipway"] as Button
	# Yalniz lisansi eksik kizak normal gorunur, faturasi yerine lisans bedeli yazar.
	_check(slip.visible and slip.modulate.a > 0.9 and (main._menu_costs["slipway"] as Label).text.begins_with("lisans"),
		"lisansli kizak normal gorunmuyor ya da bedeli yazmiyor")
	_check(not (main._palette_buttons["refinery"] as Control).visible, "iki adim uzaktaki rafineri gorunuyor")
	_check((main._palette_buttons["electrolyzer"] as Button).modulate.a > 0.9, "acik elektrolizor soluk")
	# Boy sekmeleri (docs/15): acilmamis buyuk boy gorunmez, sekmesi de yok.
	_check(not (main._palette_buttons["warehouse_2"] as Control).visible, "acilmamis buyuk ambar palette")
	var gid: String = main._group_of("warehouse")
	_check(int(main._group_tier[gid]) == 1, "depo menusu kucuk boyda acilmiyor")
	_check(not (main._group_tier_tabs[gid][2] as Control).visible, "bos buyuk boy sekmesi gorunuyor")
	# Tek boy gorunurken "en buyukler" kutusu da boy etiketi de yok: menu eskisi gibi.
	_check(main.big_only and not (main._group_big_checks[gid] as Control).visible, "tek boy gorunurken 'en buyukler' kutusu gorunuyor")
	_check(not (main._menu_sizes["warehouse"] as Control).visible, "tek boy gorunurken boy etiketi yaziyor")
	var tool0: String = main._tool
	var research0: Dictionary = sim.world().research.duplicate()
	sim.world().research["rob_truss"] = 1
	sim.world().research["rob_autonomy"] = 2
	main._filter_palette()
	_check_big_only(gid)
	# Kutu kapali: bugunku gibi boy sekmeleri.
	main._set_big_only(false)
	main._set_group_tier(gid, 1)
	_check((main._group_tier_tabs[gid][2] as Control).visible, "acilan buyuk boy sekmesi gorunmuyor")
	_check(not (main._palette_buttons["warehouse_2"] as Control).visible, "kucuk sekmede buyuk ambar gorunuyor")
	_check((main._palette_buttons["warehouse"] as Control).visible, "kucuk sekmede kucuk ambar yok")
	main._set_group_tier(gid, 2)
	_check((main._palette_buttons["warehouse_2"] as Control).visible, "buyuk sekmede buyuk ambar yok")
	_check(not (main._palette_buttons["warehouse"] as Control).visible, "buyuk sekmede kucuk ambar gorunuyor")
	sim.world().research = research0
	main._set_group_tier(gid, 1)
	main._set_big_only(true)
	main._set_tool(tool0)
	main._filter_palette()
	_check(main._tool == tool0, "deneme: secili arac geri gelmedi: %s" % main._tool)
	# Tek arastirmayla acilan modul bilim renginde ve isaretiyle gorunur;
	# dokununca arastirmayi siraya almayi sorar.
	# Buyuk radyator: radyator kurulu, Iki fazli sogutma (on kosulsuz) eksik.
	sim.world().ever_built["radiator"] = true
	main._filter_palette()
	var near := "radiator_2"
	_check(sim.world().research_unlock(near) == "isi_twophase", "buyuk radyator tek arastirmayla acilmiyor")
	if near != "":
		var nid: String = sim.world().research_unlock(near)
		_check(bool(main._palette_ok.get(near, false)) and (main._menu_flasks[near] as Control).visible,
			"arastirmayla acilan modul bilim isaretiyle gorunmuyor: %s" % near)
		# "En buyukler" kipi: kurulabilen kucuk radyator ile tek arastirmalik
		# buyugu ayni listede, boylari yaninda.
		_check(main.big_only and (main._palette_buttons["radiator"] as Control).visible
			and (main._palette_buttons[near] as Control).visible, "kucuk radyator ile arastirmalik buyugu birlikte listelenmiyor")
		_check((main._menu_sizes["radiator"] as Label).visible and (main._menu_sizes["radiator"] as Label).text == "Küçük"
			and (main._menu_sizes[near] as Label).visible and (main._menu_sizes[near] as Label).text == "Büyük",
			"radyator satirlarinda boy yazmiyor")
		main._pick_module(near)
		if sim.world().queue_blocker(nid) == "":
			_check(main._tool != near and main._confirm.visible and main._confirm_title.text.contains("araştırılsın"),
				"arastirmayla acilan modul siraya almayi sormadi")
			main._on_confirm_ok()
			_check(sim.world().is_queued(nid), "onay arastirmayi siraya almadi")
			sim.world()._do_unqueue_research(nid)
		else:
			_check(main._tool != near and not main._confirm.visible, "laboratuvarsiz arastirma siraya sordu")
		# Sirada (dogrudan siraya konur): turuncu, "◷ suruyor"; dokununca arastirmanin adi ve ilerlemesi.
		if not sim.world().is_queued(nid):
			sim.world().research_queue.append(nid)
		main._filter_palette()
		_check((main._menu_flasks[near] as Control).modulate == main.C_SCI_QUEUED
			and (main._menu_costs[near] as Label).text.contains("sürüyor"),
			"siradaki arastirmayla acilan modul farkli gorunmuyor")
		main._pick_module(near)
		_check(main._tool != near and not main._confirm.visible and main._help.visible
			and main._help_title.text.contains(main.content.get_science(nid).name)
			and main._help_text.text.contains("lerleme %"),
			"siradaki arastirma penceresi acilmadi: " + main._help_title.text)
		main._close_help()
		sim.world()._do_unqueue_research(nid)
		main._filter_palette()
	var credits := sim.credits
	main._pick_module("slipway")
	_check(main._tool != "slipway", "kilitli kizak secilebildi")
	_check(main._confirm.visible, "kilitli kizak lisans sormadi")
	main._on_confirm_ok()
	_check(sim.has_license("shipbuilding"), "onay lisansi almadi")
	_check(sim.credits == credits - main.content.get_license("shipbuilding").credits, "lisans bedeli dusmedi")
	_check(not (main._menu_costs["slipway"] as Label).text.begins_with("lisans"), "lisanstan sonra bedel hala lisans")
	main._pick_module("slipway")
	_check(main._tool == "slipway", "lisanstan sonra kizak secilemedi")
	main._cancel_design()


func _check_nea() -> void:
	var sim: Sim = main.sim
	sim.apply_action({ "type": "buy_license", "license": "shipbuilding" })
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "slipway" })
	sim.apply_action({ "type": "commit" })
	# Gemiler yalniz Gemi Limani'na yanasir: liman yokken gelen gemi
	# istasyonun yakininda bekler ve sahnede gorunur.
	var waiter := Sim.Ship.new()
	waiter.id = 4242
	waiter.def_id = "work_ship"
	waiter.design = main.content.get_variant("work_ship", "mk1").design.duplicate(true)
	waiter.state = Sim.ShipState.DOCKING
	waiter.stall = Sim.ShipStall.NO_BERTH
	sim.ships.append(waiter)
	main._sync_slip_ships()
	_check(main.view._hold_ships.size() == 1, "limani bekleyen gemi sahnede yok")
	_check(main._ship_stall_text(waiter).contains("Gemi Limanı yok"), "liman yok uyarisi yok: " + main._ship_stall_text(waiter))
	# Uzaktan gelen gemi varistan once gorunur, bekleme yerine yavaslayarak gelir.
	waiter.state = Sim.ShipState.TRANSIT
	waiter.arrive_tick = sim.tick + main.content.scenario.dock_ticks
	main._sync_slip_ships()
	var hs: Dictionary = main.view._hold_ships.get(0, {})
	_check(not hs.is_empty() and (hs["root"] as Node3D).position.distance_to(hs["hold"]) > 100.0,
		"uzaktan gelen gemi uzakta gorunmuyor")
	sim.ships.erase(waiter)
	main._sync_slip_ships()
	_check(main.view._hold_ships.is_empty(), "giden bekleyen gemi sahnede kaldi")
	sim._spawn_built("ship_port", 0, 2)
	sim._recalc_station()
	# Kurulum is ister (docs/12): is gemisi gelince kizagi hizla kurar.
	_check(sim.spawn_ship_from_earth("work_ship") != null, "is gemisi gelmedi")
	var slip := sim.module_at(2, 0)
	_fill_until(func() -> bool: return slip != null and slip.is_built())
	_check(slip != null and slip.is_built(), "kizak kurulmadi")
	if slip == null:
		return
	# Bos kizakta tek dugme: tersane (docs/11 §2.4, G14).
	main._open_inspector(slip.id)
	var open_b := _button_with(main._inspect_actions, "Gemi inşa et")
	_check(open_b != null, "bos kizakta gemi insa et dugmesi yok")
	if open_b != null:
		open_b.pressed.emit()
	_check(main._sd_slip == slip.id and main._sd_bar.visible and not main._view_bar.visible,
		"tersane acilmadi")
	_check(main._sd_type_buttons.size() == main.content.ship_order.size(),
		"tersanede %d tur var" % main._sd_type_buttons.size())
	# Spektroskopi I yokken robotik kollu cekirdek gemisi kilitli.
	# Tek arastirma eksik: dugme "Arastir: ..." olur, bilim renginde; insa etmez.
	main._sd_pick_type("core_ship")
	_check(main._sd_status.text.contains("araştırması") and main._sd_build.text.begins_with("Araştır:")
		and main._sd_build.icon != null, "kilitli cekirdek gemisi arastirmaya yonlendirmiyor: " + main._sd_build.text)
	var ships_before: int = main.sim.ships.size()
	main._sd_build.pressed.emit()
	_check(main.sim.ships.size() == ships_before, "kilitli cekirdek gemisi kizaga girdi")
	if main._confirm.visible:
		main._close_confirm()
	# Surum dugmeleri: tankerde Mk1, Mk2; kilitli olan secilince insa kapali.
	main._sd_pick_type("tanker")
	_check(main._sd_variant_buttons.size() == main.content.get_ship("tanker").variants.size(),
		"tanker surumleri dugme olmadi")
	_check(main._sd_variant == "mk1", "acik son surum secili gelmedi: " + main._sd_variant)
	main._sd_pick_variant("mk2")
	_check((main._sd_build.disabled or main._sd_build.text.begins_with("Araştır:")) and main._sd_variant_buttons["mk2"].button_pressed,
		"kilitli Mk2 tanker kurulabiliyor")
	_check(main._sd_design == main.content.get_variant("tanker", "mk2").design, "kizakta secili surum gorunmuyor")
	# Onizlemede parcaya dokunulur: kutu parcanin bilgisini gosterir, ikinci dokunus gemiye doner.
	_check(main.view.pick_slip == main._sd_slip, "tersanede parca secimi acik degil")
	var pi := -1
	for i in main._sd_design.size():
		if String(main._sd_design[i]["p"]) == "engine":
			pi = i
	main._on_ship_part_tapped(pi)
	_check(main._sd_part == pi and main._sd_info_title.text == main.content.get_ship_part("engine").name
		and main.view._highlight_part == pi, "parca bilgisi gorunmuyor: " + main._sd_info_title.text)
	main._on_ship_part_tapped(pi)
	_check(main._sd_part == -1 and main._sd_info_title.text.contains("Tanker"), "ikinci dokunus gemiye donmedi")
	main._on_ship_part_tapped(pi)
	main._sd_pick_variant("mk1")
	_check(main._sd_part == -1, "govde degisince parca secimi kalmadi")
	# Kenar yumusatma: varsayilan acik, ana menudeki kutu kapatir.
	_check(main.antialias and main.get_viewport().msaa_3d == Viewport.MSAA_2X and main._aa_check.button_pressed,
		"kenar yumusatma varsayilan acik degil")
	main._aa_check.button_pressed = false
	_check(not main.antialias and main.get_viewport().msaa_3d == Viewport.MSAA_DISABLED, "kutu kenar yumusatmayi kapatmadi")
	main._aa_check.button_pressed = true
	_check(main.get_viewport().msaa_3d == Viewport.MSAA_2X, "kutu kenar yumusatmayi acmadi")
	# Dusuk grafik: golge ve kenar yumusatma kapanir, kutu geri acar.
	main._low_check.button_pressed = true
	_check(main.low_gfx and not main.view._sun.shadow_enabled and main.view._workers.low
		and main.get_viewport().msaa_3d == Viewport.MSAA_DISABLED and main._aa_check.disabled, "dusuk grafik uygulanmadi")
	main._low_check.button_pressed = false
	_check(not main.low_gfx and main.view._sun.shadow_enabled and not main.view._workers.low
		and main.get_viewport().msaa_3d == Viewport.MSAA_2X, "dusuk grafik geri alinmadi")
	_check(main._on_base_screen(), "tersane us ekrani sayilmadi")
	main.map_open = true
	_check(not main._on_base_screen(), "harita us ekrani sayildi (fps olculmemeli)")
	main.map_open = false
	sim.research["kes_spec_water"] = 1
	main._sd_pick_type("core_ship")
	_check(main._sd_status.text.contains(main.content.get_ship("core_ship").short_name) and not main._sd_build.disabled,
		"acik cekirdek gemisi kurulamaz gorunuyor: " + main._sd_status.text)
	_check(main._sd_info_table.get_children().any(func(c: Node) -> bool: return c is Label and (c as Label).text.contains("istasyon kurar")),
		"bilgi kutusu kolu soylemiyor")
	main._sync_view(true)
	_check(main.view._ships_root.find_children("*", "MeshInstance3D", true, false).size() > main._sd_design.size(), "surum 3D'de parca ve baglantilarla cizilmedi")
	_check(main._sd_info.visible and main._sd_info_title.text.contains("Çekirdek Gemisi"), "sol ust bilgi kutusu yok")
	main._sd_build.pressed.emit()
	_check(main._sd_slip == 0 and main._view_bar.visible, "insa et tersaneyi kapatmadi")
	var sh: Sim.Ship = null
	for s in sim.ships:
		if s.def_id == "core_ship":
			sh = s
	_check(sh != null, "cekirdek gemisi listede yok")
	_check(sh != null and sh.design == main.content.get_ship("core_ship").design,
		"gemi surumun parcalariyla kurulmadi")
	if sh == null:
		return
	_fill_until(func() -> bool: return sh.state == Sim.ShipState.READY)
	main._open_inspector(slip.id)    # tersane denetciyi kapatmisti
	main._refresh()
	_check(sh.state == Sim.ShipState.READY, "cekirdek gemisi bitmedi")
	_check(main._inspect_label.text.contains("hazır"), "denetci hazir gemiyi soylemiyor")
	_check(main.has_badge(main._map_button), "hazir gemi Harita dugmesini isaretlemedi")
	sim.asteroids_found = true
	main._map_level = MapView.Level.BELT
	main._show_ship(sh.id)
	_check(main.map_open and main._map_selected == "ship:%d" % sh.id, "Gorev ver haritayi gemiyle acmadi")
	var t: ContentDb.NeaTarget = main.content.nea_targets()[0]
	_check(main._map.node_at(main._map.node_rect(t.id)[0]) == t.id, "adaya dokunus adayi bulmadi")
	main._on_map_node(t.id)
	main._refresh_map()
	_check(main._strip.visible and main._strip_title.visible, "adayda takvim seridi ya da basligi yok")
	_check(main._strip_title.text.begins_with("Yeşil (ucuz) pencere"), "pencere satiri yanlis: " + main._strip_title.text)
	main._unlocks_seeded = true
	sim.research["kes_spec_feni"] = 1
	sim._effects_valid = false
	main._check_unlocks()
	_check(main._news.visible and main._news_label.text.contains("Spektroskopi II")
		and "\n".join(main._news_details).contains("asteroidin analizi yapıldı"),
		"spektroskopi duyurusu ustte yok: " + main._news_label.text)
	_check(main._news.mouse_filter == Control.MOUSE_FILTER_IGNORE and (main._sci_open or not main._news.get_global_rect().intersects(main._speed_button.get_global_rect())) and main._news_help.visible,
		"duyuru hiz dugmesini kapatiyor, dokunusu engelliyor ya da ayrinti dugmesi yok")
	# Ayrintili duyurunun "?" dugmesi uzun metni yardim kutusunda acar.
	(main._news_help as Button).pressed.emit()
	_check(main._help.visible and main._help_text.text.contains("asteroidin analizi") and not main._news.visible,
		"duyuruya dokununca ayrinti acilmadi")
	main._close_help()
	_check(main._map_text.text.contains("Çap ~") and not main._map_text.text.contains("Δv"), "aday paneli sade degil: " + main._map_text.text)
	var acts: Array[String] = []
	for b in main._map_extra.find_children("*", "Button", true, false):
		acts.append((b as Button).text)
	_check(acts.has("Hemen (pahalı)") or acts.has("Hemen (yeşil pencerede)"), "hazir cekirdek gemisi icin gonder dugmeleri yok: %s" % str(acts))
	var green: bool = t.is_green(sim.tick)
	var plan_b: Button = null
	for b in main._map_extra.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("Planla"):
			plan_b = b
	var heads: Array = main._map_extra.get_children().filter(func(c: Node) -> bool: return c is Label)
	_check(not heads.is_empty() and (heads[0] as Label).text.begins_with("Çekirdek gemisi gönder"), "gonder basligi yok")
	_check(plan_b != null and plan_b.disabled == green and (green or plan_b.text.contains("sonra")),
		"Planla dugmesi duruma uymuyor (yesil=%s)" % green)
	main._launch(sh.id, t.id, true)
	sh.fuel = main.content.get_ship("core_ship").fuel_capacity
	var guard := 0
	while sim.outposts.is_empty() and guard < 20000:
		sim.step()
		guard += 1
	_check(sim.outposts.size() == 1, "cekirdek gemisi istasyon kurmadi: durum %d durak %d at %d berth %d kargo %s" % [sh.state, sh.stall, sh.at, sh.berth, sh.cargo])
	if sim.outposts.is_empty():
		return
	# Gemi istasyonda kalir (docs/11 G12): panelde geri cagirma.
	sim.step()
	main._show_ship(sh.id)
	main._refresh_map()
	var ship_acts: Array[String] = []
	for b in main._map_extra.find_children("*", "Button", true, false):
		ship_acts.append((b as Button).text)
	_check(ship_acts.has("Şafak'a geri çağır"), "istasyondaki kollu gemide geri cagirma yok: %s" % str(ship_acts))
	_check(not ship_acts.any(func(t: String) -> bool: return t.begins_with("Yükselt")),
		"tek surumlu gemide yukseltme var: %s" % str(ship_acts))
	_check(main._map_text.text.contains("robot gibi"), "panel kolun calistigini soylemiyor")
	main._close_map()
	_check_refit(main, sim, slip)
	main._refresh()
	_check_logistics(main, sim)
	main._on_map_node(t.id)
	main._on_map_node(t.id)
	_check(not main.map_open and main._focus == 1, "asteroit istasyonuna gecilmedi")
	_check(main._title.text.begins_with(t.name), "ust panel asteroit adini gostermiyor")
	_check(main.view._rock.visible and float(main.view._earth_mat.get_shader_parameter("altitude")) > 1e5,
		"asteroitte Dunya zemini gorunuyor (yildizlar kalir, Dunya uzak nokta)")
	main._refresh()
	_check(not main._order_row.visible, "asteroitte Dunya siparis dugmeleri gorunuyor")
	main._enter_design()
	_check((main._palette_buttons["regolith_digger"] as Control).visible, "asteroitte kazici palette yok")
	_check(not (main._palette_buttons["thruster"] as Control).visible, "asteroitte itici palette")
	main._set_tool("regolith_digger")
	main._on_cell_tapped(Vector2i(0, 1))    # (1,0) kolun Kontrol modulu (docs/11 G12)
	main._accept_design()
	var o: Sim = sim.outposts[0]
	_check(o.module_at(0, 1) != null and o.module_at(0, 1).def_id == "regolith_digger",
		"asteroitteki tasarim asteroit istasyonuna uygulanmadi")
	_check(sim.module_at(1, 0).def_id == "truss", "asteroit tasarimi Safak'a sizdi")
	var last: Dictionary = main.replay.actions[main.replay.actions.size() - 1]
	_check(int((last["action"] as Dictionary).get("station", 0)) == 1, "asteroit eylemi istasyon anahtari almadi")
	main._open_map()
	main._on_map_node("station")
	_check(main._focus == 0 and not main.view._rock.visible, "Safak'a donulmedi")
	main._enter_design()
	_check(not (main._palette_buttons["regolith_digger"] as Control).visible, "Safak'ta kazici palette")
	# Regolit madende kalir: onu isleyen ve depolayan modul Safak'in menusunde yok.
	for mid in ["refinery", "regolith_silo", "metal_refinery", "pgm_refinery", "ree_refinery"]:
		_check(not (main._palette_buttons[mid] as Control).visible and not main._fits_here(mid), "Safak'ta %s palette" % mid)
	_check(main._fits_here("metal_silo") and main._fits_here("carbon_silo"), "Safak'ta metal / karbon silosu menuden cikti")
	# Otomatik yerlestir: secilen modul taslakta en iyi yere konur, kamera kayar.
	var auto0: bool = main.auto_place
	main._auto_check.button_pressed = true
	var n0: int = main._dst().modules.size()
	main._pick_module("radiator")
	var placed: Dictionary = main._ops[main._ops.size() - 1] if not main._ops.is_empty() else {}
	_check(main._dst().modules.size() > n0 and String(placed.get("module", "")) == "radiator",
		"otomatik yerlestir modulu koymadi")
	_check(main.view.gliding(), "kamera kayma hareketi baslamadi")
	for _i in 200:
		main.view.step_glide(0.05)
	_check(not main.view.gliding(), "kamera kaymasi bitmedi")
	main.view.pitch = main.view.PITCH_TOP
	main.view._update_camera()
	var seen: Vector2 = main.view.screen_of(Vector2i(int(placed.get("x", 0)), int(placed.get("y", 0))))
	_check(seen.y > 0.0 and seen.y < main._design_bar.get_global_rect().position.y, "yeni modul gorunen alanda degil: %s" % seen)
	_check_draft_extend()
	_check_layout_add()
	main._auto_check.button_pressed = auto0
	main._cancel_design()


## Hedef (docs/05 karar 7-9): bilgi kutusunda ozet satiri, Hedef sayfasinda uc
## satir; satis sayaca yazilir; ulasilan hedef pencere acar, hepsi dolunca zafer.
func _check_goals() -> void:
	var sim: Sim = main.sim
	main._refresh()
	_check(main._goal_line.text.contains("PGM") and main._goal_line.text.contains("Ni")
		and main._goal_line.text.contains(main.SYM_POWER), "bilgi kutusunda hedef satiri yok: " + main._goal_line.text)
	_check(main.INFO_TABS[0] == "hedef" and main._info_tab_buttons.has("hedef"), "Hedef ilk sekme degil")
	main._open_info("hedef")
	_check(main._info.visible and main._info_tab == "hedef", "Hedef sayfasi acilmadi")
	_check(main._goal_rows.size() == 3, "Hedef sayfasinda uc satir yok: %d" % main._goal_rows.size())
	var page: Control = main._info_pages["hedef"]
	for want in ["PGM", "Nikel", "Enerji"]:
		_check(_texts(page).has(want), "Hedef sayfasinda %s satiri yok" % want)
	_check(_texts(page).any(func(s: String) -> bool: return s.contains("0 / 3 Mt")), "nikel hedefi 3 Mt yazmiyor: " + str(_texts(page)))
	_check(_texts(page).any(func(s: String) -> bool: return s.contains("0 / 400 t")), "PGM hedefi 400 t yazmiyor")
	_check(_texts(page).any(func(s: String) -> bool: return s.contains("0 / 20 TW")), "enerji hedefi 20 TW yazmiyor")
	# Satis sayaca yazilir ve sayfada gorunur.
	sim._note_delivery("pgm", 100000 * 1000)
	main._refresh_info()
	_check(_texts(page).any(func(s: String) -> bool: return s.contains("100 / 400 t") and s.contains("%25")),
		"teslimat sayfada gorunmuyor: " + str(_texts(page)))
	_check((main._goal_rows[0][2] as ProgressBar).value == 250, "PGM cubugu ceyrek dolu degil")
	main._refresh()
	_check(main._goal_line.text.contains("PGM %25"), "bilgi kutusu teslimati yazmiyor: " + main._goal_line.text)
	# Enerji (docs/05 Gunes Kusagi): us yokken nasil baslanacagi.
	_check(_texts(page).any(func(s: String) -> bool: return s.contains("Güneş Kuşağı")),
		"enerji satiri nasil baslanacagini yazmiyor: " + str(_texts(page)))
	_check(main._cash_label("sale:energy") == "Satış: Enerji", "kasada enerji satisinin adi yok")
	main._close_info()
	_check_belt()
	main._open_info("hedef")
	# Hedefe ulasilinca pencere acar; ulasilan hedef tarihle ve yesil gorunur.
	main._close_help()
	sim._note_delivery("pgm", 300000 * 1000)
	sim._check_goals()
	_check(sim.goal_met_tick("pgm") == sim.tick, "PGM hedefine ulasilmadi")
	main._refresh()
	_check(main._help.visible and main._help_title.text.contains("PGM hedefine ulaşıldı"),
		"hedef penceresi acilmadi: " + main._help_title.text)
	_check(_texts(page).any(func(s: String) -> bool: return s.begins_with(main.SYM_OK)), "ulasilan hedef isaretli degil")
	_check(main._goal_line.text.contains("PGM " + main.SYM_OK), "bilgi kutusunda ulasilan hedef isaretli degil")
	_check(main._news_since() == "Hedefe ulaşıldı" or main._news_mark.get("goals", 0) == 1, "hedef haber olmadi")
	main._close_help()
	main._refresh()
	_check(not main._help.visible, "hedef penceresi yeniden acildi")
	# Hepsi dolunca zafer penceresi.
	sim.goals_met["nickel"] = sim.tick
	sim.goals_met["energy"] = sim.tick
	main._refresh()
	_check(main._help.visible and main._help_title.text.contains("Zafer"), "zafer penceresi acilmadi: " + main._help_title.text)
	_check(_texts(page).any(func(s: String) -> bool: return s.begins_with("Zafer:")), "Hedef sayfasi zaferi yazmiyor")
	main._close_help()
	main._close_info()
	# Yeni oyunda pencere acilmaz, sayac sifirdan baslar.
	main._start_new_game()
	main._refresh()
	_check(not main._help.visible and main.sim.goals_met.is_empty(), "yeni oyunda hedef penceresi acildi")


## Gunes Kusagi (docs/05): harita dugumu, guc ussunun sahnesi, Kusak sayfasi,
## Hedef sayfasinda guc ve gelir. Us, denemenin sonunda kaldirilir.
func _check_belt() -> void:
	var sim: Sim = main.sim
	var had: int = sim.research_level("enj_sps")
	for mid in ["belt_core", "sps_array", "sps_beam", "rectenna"]:
		_check(main.MODULE_SYMBOLS.has(mid), "guc ussu modulunun simgesi yok: " + mid)
	# Arastirilmadan haritada yok; arastirilinca Dunya ve Ay gorunumunde.
	sim.research.erase("enj_sps")
	sim._effects_valid = false
	main._open_map()
	main._refresh_map()
	_check(not main._map._nodes.has("geo"), "arastirilmadan Gunes Kusagi haritada")
	sim.research["enj_sps"] = 1
	sim._effects_valid = false
	main._map_key = ""
	main._refresh_map()
	_check(main._map._nodes.has("geo") and String(main._map._nodes["geo"]["kind"]) == "power", "Gunes Kusagi haritada yok")
	main._map.set_level(MapView.Level.MOON)
	_check(main._map.shown("geo") and float(main._map.node_rect("geo")[1]) > 0.0, "Gunes Kusagi Dunya ve Ay gorunumunde cizilmiyor")
	main._map.set_level(MapView.Level.BELT)
	_check(not main._map.shown("geo"), "Gunes Kusagi kusak gorunumunde de ciziliyor")
	main._on_map_node("geo")
	_check(main._map_title.text.begins_with("Güneş Kuşağı") and main._map_text.text.contains("Δv")
		and main._map_text.text.contains("hep açık"), "guc yeri paneli eksik: %s / %s" % [main._map_title.text, main._map_text.text])
	_check(not main._strip.visible and not main._spec.visible, "guc yerinde takvim ya da tayf seridi gorunuyor")
	# Us kurulur (yolculuksuz), diziler ve aktarim modulu konur.
	var sh := Sim.Ship.new()
	sh.id = sim._next_ship_id
	sim._next_ship_id += 1
	sh.design = main.content.get_variant("core_ship", "mk1").design.duplicate(true)
	sh.def_id = sim.ship_def(sh).id
	sh.target = "geo"
	sim.ships.append(sh)
	sim._found_outpost(sh)
	sim.ships.erase(sh)
	var belt: Sim = sim.outposts[sim.outposts.size() - 1]
	_check(belt.is_power() and belt.site == "geo", "guc ussu kurulmadi")
	for i in 12:
		belt._spawn_built("sps_array", 100 + i * 3, 0)
	belt._spawn_built("sps_beam", 100, 10)
	belt._recalc_station()
	main._map_key = ""
	main._refresh_map()
	_check(main._map_text.text.contains("Güç üssü: ") and main._map_text.text.contains("3000 MW"),
		"harita guc ussunun gucunu yazmiyor: " + main._map_text.text)
	# Ikinci dokunus usse girer: kaya yok, Dunya uzakta, golge yok.
	main._on_map_node("geo")
	_check(not main.map_open and main._focus == belt.station_id, "guc ussune gecilmedi")
	_check(main._title.text.begins_with("Güneş Kuşağı"), "ust panel Gunes Kusagi'ni gostermiyor: " + main._title.text)
	var alt := float(main.view._earth_mat.get_shader_parameter("altitude"))
	_check(not main.view._rock.visible and alt > 30000.0 and alt < 40000.0, "guc ussunun sahnesi GEO degil (irtifa %s)" % alt)
	main._refresh()
	_check(main._clock.text.contains("güç üssü") and main._clock.text.contains("sürekli"), "saat golgesizligi yazmiyor: " + main._clock.text)
	_check(not main._order_row.visible, "guc ussunde Dunya siparis dugmeleri gorunuyor")
	# Kusak sayfasi: zincir, bosa giden guc, kurma satirlari; bos sekmeler gizli.
	main._open_info("yorunge")
	var tabs: Dictionary = main._info_tab_buttons
	_check((tabs["yorunge"] as Button).text == "Kuşak", "sekmenin adi Kusak degil: " + (tabs["yorunge"] as Button).text)
	_check(not (tabs["maden"] as Button).visible and not (tabs["yakit"] as Button).visible and not (tabs["uretim"] as Button).visible,
		"guc ussunde maden/yakit/imalat sekmeleri gorunuyor")
	_check(main._belt_card.visible and not main._rock_card.visible, "Kusak karti gorunmuyor ya da asteroit karti acik")
	var page: Control = main._info_pages["yorunge"]
	for want in ["12 GW", "10 GW", "%30", "3000 MW"]:
		_check(_grid_has(main._belt_grid, want), "Kusak tablosunda %s yok: %s" % [want, str(_texts(main._belt_grid))])
	_check(main._belt_sum.text.contains("Dünya'ya inen 3000 MW") and main._belt_sum.text.contains("₢/gün"), "Kusak ozeti eksik: " + main._belt_sum.text)
	_check(main._belt_note.visible and main._belt_note.text.contains("2000 MW boşa gidiyor"), "bosa giden guc yazmiyor: " + main._belt_note.text)
	for base in ["sps_array", "sps_beam"]:
		var plus: Array = main._quick_buttons.filter(func(e: Array) -> bool: return String(e[1]) == base and page.is_ancestor_of(e[0]))
		_check(plus.size() == 1 and (plus[0][0] as Button).visible, "Kusak sayfasinda %s kurma dugmesi yok" % base)
	main._show_info_tab("maden")
	_check(main._info_tab == "yorunge", "guc ussunde gizli sekme acildi: " + main._info_tab)
	# Hizli kurma usse gider; ikinci aktarim modulu siraya girer.
	_check(main._do(main._at({ "type": "quick_build", "module": "sps_beam" })), "guc ussunde aktarim modulu siraya alinamadi")
	_check(belt.instance_count("sps_beam") == 2 and sim.instance_count("sps_beam") == 0, "aktarim modulu guc ussune konmadi")
	# Hedef sayfasi: yere inen guc ve gelir.
	main._show_info_tab("hedef")
	var goals: Control = main._info_pages["hedef"]
	_check(_texts(goals).any(func(s: String) -> bool: return s.contains("3000 MW / 20 TW")),
		"yere inen guc Hedef sayfasinda gorunmuyor: " + str(_texts(goals)))
	_check(_texts(goals).any(func(s: String) -> bool: return s.begins_with("Gelir ") and s.contains("₢/gün") and s.contains("boşa gidiyor")),
		"enerji geliri ya da darbogaz Hedef sayfasinda yok: " + str(_texts(goals)))
	main._close_info()
	# Safak'a donus: sekmeler ve sahne eski halinde; us kaldirilir.
	main._set_focus(0)
	main._open_info("yorunge")
	_check((tabs["maden"] as Button).visible and (tabs["yorunge"] as Button).text == "Yörünge" and not main._belt_card.visible,
		"Safak'a donunce sekmeler duzelmedi")
	_check(is_equal_approx(float(main.view._earth_mat.get_shader_parameter("altitude")), 400.0), "Safak'a donunce Dunya yakina gelmedi")
	# Guc Alicisi: Safak'in Guc ve Isi sayfasinda kusaktan gelen guc, kurma
	# dugmesi ve kusagin ekranina gecis.
	main._show_info_tab("enerji")
	main._refresh_energy_page()
	main._refresh_quick()
	_check(main._energy_beam_row.visible and main._energy_beam.text.contains("alıcı yok") and main._energy_beam_go.visible,
		"alicisiz Safak'ta kusak satiri eksik: " + main._energy_beam.text)
	var power_page: Control = main._info_pages["enerji"]
	var rx_plus: Array = main._quick_buttons.filter(func(e: Array) -> bool: return String(e[1]) == "rectenna" and power_page.is_ancestor_of(e[0]))
	_check(rx_plus.size() == 1 and (rx_plus[0][0] as Button).visible, "Guc ve Isi sayfasinda alici kurma dugmesi yok")
	sim._spawn_built("rectenna", 70, 70)
	sim.run_ticks(1)
	_check(sim.beam_share == 1000 and sim.beam_power() == 10000, "alici kusaktan guc almiyor (pay %d)" % sim.beam_share)
	main._refresh_energy_page()
	_check(main._energy_beam.text.contains("Güneş Kuşağı'ndan: 600 kW") and main._energy_beam.text.contains("kesintisiz"),
		"kusaktan gelen guc yazmiyor: " + main._energy_beam.text)
	_check(_grid_has(main._energy_grid, "Alıcı"), "uretim tablosunda alici yok")
	main._energy_beam_go.pressed.emit()
	_check(main._focus == belt.station_id and main._info_tab == "yorunge" and main._belt_card.visible, "Kusak dugmesi guc ussunun ekranini acmadi")
	main._refresh_orbit_page()
	_check(_grid_has(main._belt_grid, "Üslerin alıcıları") and _grid_has(main._belt_grid, "2999 MW"),
		"uslerin cektigi guc Kusak tablosunda yok: " + str(_texts(main._belt_grid)))
	main._set_focus(0)
	for m in sim.modules.duplicate():
		if m.def_id == "rectenna":
			sim._vacate(m)
			sim.modules.erase(m)
	sim._recalc_station()
	sim.beam_share = 0
	main._close_info()
	sim.outposts.erase(belt)
	if had > 0:
		sim.research["enj_sps"] = had
	else:
		sim.research.erase("enj_sps")
	sim._effects_valid = false
	main._map_selected = ""
	main._map_key = ""
	main._logi_key = ""
	main._refresh()


## Agacin altindaki "Iyilestirmeler" izgarasindaki kartlar (hicbir bagi olmayanlar).
func _alone_cards() -> int:
	var n := 0
	for c in main._sci_body.find_children("*", "HFlowContainer", true, false):
		for b in c.get_children():
			if b is Button and (b as Button).toggle_mode and not main._sci_cards.values().has(b):
				n += 1
	return n


## Bilim ekrani (docs/14, docs/05 "Tek bilim"): laboratuvarsiz agac gri, kurma
## yollari dugmede; enstitu onayla kurulur, detaydan siraya eklenir.
func _check_science() -> void:
	var sim: Sim = main.sim
	sim.credits = 1000000
	main._open_science()
	_check(main._sci_open and not main.view.visible, "bilim ekrani acilmadi")
	_check(main._sci_tabs.keys() == ["A", "K"], "bilim sekmeleri Arastirma ve Kesif degil: %s" % str(main._sci_tabs.keys()))
	main._set_sci_tab("A")
	_check(main._sci_ground.visible and main._sci_shade.visible, "Arastirma sekmesinde firlatma merkezi yok")
	# Dunya'dan kapsul istenince roket kalkar; 2 dk dolmadan ikincisi kalkmaz; oyuna dokunmaz.
	main._sci_ground.size = Vector2(540, 1170)
	main._watch_launches()
	main._launch_last_ms = -10000000
	var tick0: int = sim.tick
	var cr0: int = sim.credits
	main._do({ "type": "order", "supplier": "earth", "items": { "struct": 1 } })
	var cr1: int = sim.credits
	main._watch_launches()
	_check(main._sci_ground.launching and main._sci_ground._cam() == 0.0, "kapsul isteyince roket kalkmadi ya da kamera izliyor")
	for i in 400:
		main._sci_ground._backdrop_step(0.05)
	_check(not main._sci_ground.launching and sim.tick == tick0 and sim.credits == cr1 and cr1 < cr0,
		"roket kadrajdan cikip rampa yenilenmedi ya da oyun etkilendi")
	main._do({ "type": "order", "supplier": "earth", "items": { "struct": 1 } })
	main._watch_launches()
	_check(not main._sci_ground.launching, "2 dk dolmadan ikinci roket kalkti")
	main._set_sci_tab("K")
	_check(not main._sci_ground.visible, "firlatma merkezi Arastirma disinda gorunuyor")
	main._set_sci_tab("A")
	var tree := main._sci_body.get_child(main._sci_body.get_child_count() - 1) as Control
	_check(tree.modulate.a < 0.9, "laboratuvarsiz agac gri degil")
	_check(_texts(main._sci_body).any(func(s: String) -> bool: return s.begins_with("Laboratuvar yok")),
		"laboratuvar yok mesaji yok")
	_check(_button_with(main._sci_body, "ARGE çekirdeği kur") != null, "laboratuvarsiz kutuda cekirdek kur dugmesi yok")
	# Tek agac: butun dugumler ayni sekmede, golge kart yok.
	_check(main._sci_cards.size() + _alone_cards() == main.content.science_order.size(),
		"agac butun dugumleri gostermiyor: %d + %d / %d" % [main._sci_cards.size(), _alone_cards(), main.content.science_order.size()])
	var found := _button_with(main._sci_body, "Enstitü kur")
	_check(found != null, "enstitu kur dugmesi yok")
	if found == null:
		return
	found.pressed.emit()
	_check(main._confirm.visible, "enstitu onay sormadi")
	main._on_confirm_ok()
	_check(sim.institute_level == 1, "onay enstituyu kurmadi")
	main._refresh_science()
	tree = main._sci_body.get_child(main._sci_body.get_child_count() - 1) as Control
	_check(tree.modulate.a > 0.9, "enstitu varken agac gri")
	_check(_texts(main._sci_body).any(func(s: String) -> bool: return s.contains("Enstitü (seviye 1)") and s.contains("puan/sa")),
		"kaynak kutusu enstituyu yazmiyor")
	_check(main._sci_status.text.contains("puan/sa") and not main._sci_status.text.contains("Dünya"),
		"ust satir tek hiz yazmiyor: " + main._sci_status.text)
	main._select_sci("mal_simulant")
	_check(main._sci_detail.visible and main._sci_detail_label.text.begins_with("Yapay asteroit toprağı"),
		"dugum detayi acilmadi")
	var add := _button_with(main._sci_detail_actions, "Sıraya ekle")
	_check(add != null, "siraya ekle dugmesi yok")
	if add != null:
		add.pressed.emit()
	_check(sim.is_queued("mal_simulant"), "dugum kuyruga girmedi")
	main._refresh_science()
	_check(_button_with(main._sci_body, "1. Yapay asteroit toprağı") != null, "kuyruk listesi dugumu gostermiyor")
	# Puan surekli birikir: ilerleme her saat degil her dakika artar.
	var t0: int = sim.tick
	while sim.tick - t0 < 2 or sim.tick % Fixed.TICKS_PER_HOUR != 1:
		sim.step()
	main._refresh_science()
	var shown_a: int = main._sci_points_now("mal_simulant")
	for i in 30:
		sim.step()
	main._refresh_science()
	var row := _button_with(main._sci_body, "1. Yapay asteroit toprağı")
	_check(main._sci_points_now("mal_simulant") > shown_a,
		"bilim ilerlemesi saat icinde artmiyor")
	_check(row != null and row.text.contains("%s / " % main._short(main._sci_points_now("mal_simulant"))),
		"sira satiri canli ilerlemeyi yazmiyor")
	# Biten arastirmadan sonra puan hemen siradakine gider.
	var second := ""
	for nid in main.content.science_order:
		if nid != "mal_simulant" and sim.queue_blocker(nid) == "":
			second = nid
			break
	_check(second != "", "ikinci arastirma bulunamadi")
	if second != "":
		sim.apply_action({ "type": "queue_research", "node": second })
		while sim.tick % Fixed.TICKS_PER_HOUR != 1:
			sim.step()
		var cost: int = sim.research_cost("mal_simulant")
		sim.world().research_progress["mal_simulant"] = cost - 1
		while sim.tick % Fixed.TICKS_PER_HOUR != Fixed.TICKS_PER_HOUR / 2:
			sim.step()
		_check(sim.research_level("mal_simulant") > 0, "arastirma bitmedi")
		var spill: int = main._sci_points_now(second)
		_check(spill > 0, "taşan puan siradakinde gorunmuyor")
		_check(main._sci_receiving(second), "siradaki arastirma canli guncellenmiyor")
		while sim.tick % Fixed.TICKS_PER_HOUR != 0:
			sim.step()
		_check(sim.research_done("mal_simulant"), "arastirma saat basinda bitmedi")
		_check(sim.research_points(second) >= spill, "saat basinda siradaki gosterilenden geri dustu: %d < %d" % [
			sim.research_points(second), spill])
	# Laboratuvar isteyen dugum enstituyle siraya alinmaz; nedeni kartta yazar.
	_check(sim.queue_blocker("kes_spec_water") == "addon"
		and main._sci_state_text("kes_spec_water").contains("gerekli"), "laboratuvar sarti kartta yazmiyor: " + main._sci_state_text("kes_spec_water"))
	main._select_sci("kes_spec_water")
	_check(_button_with(main._sci_detail_actions, "Sıraya alınamaz") != null, "laboratuvarsiz dugum siraya alinabilir gorunuyor")
	_check(main._sci_detail_text(main.content.get_science("kes_spec_water"), true).contains("Laboratuvar: ✗"),
		"ayrintida laboratuvar satiri yok")
	main._set_sci_tab("K")
	_check(main._sci_selected == "", "sekme degisince dugum secili kaldi")
	main._set_sci_tab("A")
	# Agac yatayda kaydirilmaz: her kart govdenin genisligine sigar.
	var avail: float = main._sci_avail_width()
	var widest := 0.0
	for c in main._sci_body.find_children("*", "Button", true, false):
		var cb := c as Button
		if cb.get_parent() != null and cb.get_parent().get_script() == main.SciTreeView:
			widest = maxf(widest, cb.position.x + cb.size.x)
	_check(widest > 0.0 and widest <= avail + 1.0, "bilim agaci yatay tasiyor: %.0f > %.0f" % [widest, avail])
	# Genislik ekrandan olculur: bir an genisleyen sayfa genis kalmamali.
	main._sci_body.custom_minimum_size.x = 3000
	main._sci_body.size.x = 3000
	_check(main._sci_avail_width() == avail, "agac genisligi sayfadan olculuyor")
	main._sci_body.custom_minimum_size.x = 0
	# Liman sirasi: Lojistik nedenini soyler.
	var keep: Array = sim.orders.duplicate()
	for i in 3:
		var wo := Sim.Order.new()
		wo.id = 90000 + i
		wo.supplier_id = "earth_ship"
		wo.state = Sim.OrderState.WAITING_BERTH
		wo.items = { "water": 6000000 }
		sim.orders.append(wo)
	_check(main._dock_wait_text(sim, ["water"] as Array[String]).contains("Gemi Limanı ekle")
		and main._dock_wait_text(sim, ["struct"] as Array[String]) == "", "liman sirasi uyarisi: " + main._dock_wait_text(sim))
	sim.orders = keep
	var core := _button_with(main._sci_body, "ARGE çekirdeği kur")
	_check(core != null, "cekirdek kur dugmesi yok")
	if core != null:
		core.pressed.emit()
		_check(main.design and main._mark_base == "rd_core" and not main._sci_open, "cekirdek dugmesi tasarima gecmedi")
		main._cancel_design()
		_check(main._sci_open and main._sci_tab == "A", "iptal Bilim'e donmedi")
	main._open_science()
	main._set_sci_tab("K")
	_check(_texts(main._sci_body).any(func(s: String) -> bool: return s.begins_with("Laboratuvar yok")),
		"kesif sekmesinde laboratuvar yok mesaji yok")
	_check(_texts(main._sci_body).any(func(s: String) -> bool: return s.begins_with("☄ Asteroit taraması")),
		"kesif sekmesinde tarama basligi yok")
	_check(_button_with(main._sci_body, "+") != null, "Kesifte gozlemevi kur dugmesi yok")
	# Is gucu dagilimi: tek cubuk, bilim <-> gozlem.
	if main.sim.observatory_count() == 0:
		_place_built_main("observatory")
	main._sci_key = ""
	main._set_work_fold(true)
	main._refresh_science()
	var sliders: Array = main._share_box.find_children("*", "HSlider", true, false)
	_check(sliders.size() == 1 and (sliders[0] as Control).is_visible_in_tree(), "Kesifte bilim/gozlem cubugu yok")
	if sliders.size() == 1:
		var sl: HSlider = sliders[0]
		_check(sl.value == 50.0, "cubuk ortada baslamiyor: %s" % sl.value)
		sl.value = 100
		_check(main.sim.science_share == 0, "cubuk gozlemi %100 yapmadi")
		(sl.get_parent().get_child(0) as Button).pressed.emit()
		_check(main.sim.science_share == 100 and sl.value == 90.0, "bilime %10 dugmesi calismadi")
		_check(main._sci_notes.is_visible_in_tree() and main._sci_notes.text.contains("Araştırma merkezi yok")
			and not _texts(main._share_box).any(func(s: String) -> bool: return s.contains("Araştırma merkezi yok")),
			"arastirma merkezi yok mesaji kendi kutusunda degil")
		_check(_texts(main._share_box).any(func(s: String) -> bool: return s.contains("☄ Gözlem:")), "gozlem uretimi yazmiyor")
		sl.value = 50
	_check(_texts(main._sci_body).any(func(s: String) -> bool: return s.begins_with("Bulunan asteroitler")),
		"Kesifte bulunan asteroitler yok")
	_check(_texts(main._sci_body).any(func(s: String) -> bool: return s.begins_with("✦ Anomaliler")),
		"Kesifte anomaliler yok")
	main._close_science()
	_check(main.view.visible and main._view_bar.visible, "bilim kapaninca istasyon donmedi")


func _texts(root: Node) -> Array[String]:
	var out: Array[String] = []
	for c in root.find_children("*", "Label", true, false):
		out.append((c as Label).text)
	return out


func _grid_has(root: Node, text: String) -> bool:
	for c in root.find_children("*", "Label", true, false):
		if (c as Label).text.contains(text):
			return true
	return false


func _button_with(root: Node, prefix: String) -> Button:
	for c in root.find_children("*", "Button", true, false):
		if (c as Button).text.begins_with(prefix):
			return c
	return null


## Otomatik su: dokun incelemesinde ac/kapa dugmesi, kayda girer. Gemi
## trafigi: Dunya'dan gelen bossa alt agiza, disaridan gelen ust agiza.
func _check_auto_water() -> void:
	var sim: Sim = main.sim
	var dock: Sim.StationModule = null
	for m in sim.modules:
		if m.def_id == "docking":
			dock = m
	# Yeni oyunda acik gelir; dugmeyi denemek icin once kapatilir.
	main._toggle_auto_water()
	main._open_inspector(dock.id)
	var b := _button_with(main._inspect_actions, "Otomatik su")
	_check(b != null and b.text.ends_with("Kapalı"), "dokta otomatik su dugmesi yok")
	if b != null:
		b.pressed.emit()
	_check(sim.auto_water, "otomatik su acilmadi")
	var last: Dictionary = main.replay.actions[main.replay.actions.size() - 1]
	_check(String((last["action"] as Dictionary)["type"]) == "auto_water", "otomatik su kayda girmedi")
	b = _button_with(main._inspect_actions, "Otomatik su")
	_check(b != null and b.text.contains("Açık"), "dugme acik durumu gostermiyor")
	main._close_inspector()
	# Kredi hatti: eksi bakiye borc olarak, gunluk faiziyle gorunur; dugmeler
	# hat dahil harcanabilir parayla acilir.
	sim.credits = -200000
	main._refresh()
	_check(main._credits.text.contains("faiz"), "borc faizi gorunmuyor: %s" % main._credits.text)
	# Kisa bildirim + ayrinti: sonunda "?", dokununca uzun metin.
	main._toast_msg("kisa", "uzun aciklama")
	_check(main._toast.text == "kisa  ?" and main._toast.mouse_filter == Control.MOUSE_FILTER_STOP, "ayrintili bildirimde ? yok")
	var ttap := InputEventMouseButton.new()
	ttap.button_index = MOUSE_BUTTON_LEFT
	ttap.pressed = true
	_tap(main._toast)
	_check(main._help.visible and main._help_text.text == "uzun aciklama", "bildirime dokununca ayrinti acilmadi")
	main._close_help()
	main._toast_msg("yalin")
	_check(main._toast.text == "yalin" and main._toast.mouse_filter == Control.MOUSE_FILTER_IGNORE, "ayrintisiz bildirim dokunusu tutuyor")
	# Uzun basma (telefon): yalniz isaretli ogelerde (Guc satiri) ipucu acilir;
	# siradan dugmelerde (duraklat) acilmaz.
	var pw: Label = main._power
	_check(main._long_press(pw.get_global_rect().get_center()) and main._help.visible
		and main._help_text.text == pw.tooltip_text, "uzun basma Guc ipucunu gostermedi")
	main._restore_lp_button()
	main._close_help()
	var pb: Button = main._pause_button
	_check(not main._long_press(pb.get_global_rect().get_center()) and not main._help.visible and not pb.disabled,
		"duraklat dugmesinde uzun basma ipucu acti")
	# Kasa penceresi: kredi satirina dokununca acilir; kredi hatti ve defter orada.
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	_tap(main._credits)
	_check(main._info.visible and main._info_tab == "kasa", "kredi satirina dokununca kasa acilmadi")
	_check(main._cash_line.text.begins_with("Kredi hattı"), "kasada kredi hatti yok")
	_check(main._cash_fixed.text.begins_with("Günlük sabit giderler"), "kasada sabit giderler yok")
	_check(main._cash_grid.get_child_count() >= 3 * 5, "kasa dokumu bos")
	# Diger sekmeler: guc/isi, yorunge, depo.
	_tap(main._power)
	# Katlanir ayrinti: tablo kapali baslar, dokununca acilir ve hatirlanir.
	var fold: Button = null
	for c in (main._info_pages["enerji"] as Node).find_children("*", "Button", true, false):
		if c is Button and (c as Button).theme_type_variation == "FoldButton":
			fold = c
	_check(fold != null and not main._energy_grid.is_visible_in_tree(), "guc sekmesinde kapali ayrinti yok")
	if fold != null:
		fold.pressed.emit()
		_check(main._energy_grid.is_visible_in_tree() and bool(main._fold_open.get("enerji", false)), "ayrinti acilmadi")
		fold.pressed.emit()
		_check(not main._energy_grid.is_visible_in_tree(), "ayrinti kapanmadi")
	_check(main._info_tab == "enerji" and (main._info_pages["enerji"] as Control).visible, "guce dokununca guc sekmesi acilmadi")
	_check((main._energy_bars["now"][0] as Label).text.begins_with(main.SYM_POWER) and main._energy_help.begins_with("Şimdi: tüketim"), "guc ozeti yok")
	_check((main._energy_bars["batt"][0] as Label).text.begins_with("▮ Pil:") and (main._energy_bars["heat"][0] as Label).text.contains("atım"), "pil/isi satiri yok")
	for q in [["now", "solar"], ["batt", "battery"], ["heat", "radiator"]]:
		var card: Control = main._energy_bars[q[0]][0]
		while card != null and not card is PanelContainer:
			card = card.get_parent()
		_check(main._quick_buttons.any(func(e: Array) -> bool: return e[1] == q[1] and card.is_ancestor_of(e[0])), "%s dugmesi kendi kutusunda degil" % q[1])
	_check(_grid_has(main._energy_grid, main.content.get_module("control").short_name), "guc tablosunda kontrol modulu yok")
	_check(_grid_has(main._energy_grid, "Batarya"), "guc tablosunda batarya bolumu yok")
	_tap(main._clock)
	_check(main._info_tab == "yorunge", "saat satirina dokununca yorunge sekmesi acilmadi")
	_check(main._orbit_summary.text.begins_with("İrtifa"), "yorunge ozeti yok")
	_check(_grid_has(main._orbit_grid, "Sürüklenme"), "yorunge tablosunda surukleme yok")
	var alt0: int = sim.target_altitude
	main._orbit_up.pressed.emit()
	_check(sim.target_altitude == alt0 + main.content.scenario.setpoint_step, "yorunge sekmesinden hedef yukselmedi")
	main._orbit_down.pressed.emit()
	main._show_info_tab("depo")
	_check(_grid_has(main._store_grid, main.content.get_module("control").short_name), "depo tablosunda kontrol modulu yok")
	_check(main._store_bar_rows.has("water"), "depo sekmesinde su cubugu yok")
	# Her depo ailesinin tek "+"si var; butun boylar tasarim menusunde.
	sim.world().research["rob_truss"] = 1
	var had_wh: bool = sim.world().ever_built.has("warehouse")
	sim.world().ever_built["warehouse"] = true
	main._refresh_info()
	var tq := {}
	for e in main._quick_buttons:
		if main._on_info_page(e[0]):
			tq[String(e[1])] = e[0]
	_check((tq["warehouse"] as Button).text == "+" and not tq.has("warehouse_2"), "depo sayfasinda boy basina dugme var")
	# Bilesenler tek grup ve tek "+" dugmesi (Ambar); H2 ve O2 tek grup.
	var grs: Array = main._store_groups(sim)
	_check(str(grs[0]["rids"]) == str(["struct", "mech", "elec"]) and (grs[0]["mods"] as Array) == ["warehouse"], "bilesen grubu: %s" % str(grs[0]))
	var gas := false
	for g in grs:
		if (g["rids"] as Array).has("o2"):
			gas = (g["mods"] as Array) == ["tank_gas"]
	_check(gas, "O2 grubu oksijen tankina bagli degil")
	# Dugmenin altinda adet: kurulu ve yesil "+N" insaatta.
	var have_wh := 0
	for m in sim.modules:
		if m.def_id == "warehouse" and m.is_built():
			have_wh += 1
	main._do({ "type": "quick_build", "module": "warehouse" })
	main._refresh_info()
	var wc: Array = main._store_counts["warehouse"]
	_check((wc[0] as Label).text.ends_with("×%d" % have_wh) and (wc[1] as Label).visible and (wc[1] as Label).text == "+1 inşaatta",
		"depo dugmesinin altinda adet yok: %s %s" % [(wc[0] as Label).text, (wc[1] as Label).text])
	# Adet satiri grubun en altinda, tam genislikte: "+" sutununda degil
	# (sutun yalniz dugme genisliginde kalir, cubuklara yer acilir).
	var wline: Control = (wc[0] as Control).get_parent()
	var wplus: Control = tq["warehouse"]
	var wrow: Control = wplus.get_parent().get_parent()
	_check(wline.get_parent() == wrow.get_parent() and wline.get_index() == wrow.get_index() + 1,
		"depo adet satiri grubun altinda degil")
	_check(not wplus.get_parent().is_ancestor_of(wline) and wplus.get_parent().get_child_count() == 1,
		"depo + sutununda dugmeden baska sey var")
	_check(wplus.get_parent().get_combined_minimum_size().x <= main.TOUCH_HEIGHT,
		"depo + sutunu dugmeden genis: %s" % str(wplus.get_parent().get_combined_minimum_size().x))
	_check_plus()
	# Kasayi asan insaat once sorulur; vazgecilirse kuyruga girmez.
	var asked := [false]
	main._ask_if_heavy("Dev döküm", main.content.get_module("foundry_3").cost, "Yine de kur",
		func() -> void: asked[0] = true)
	_check(main._confirm.visible and main._confirm_title.text == "Büyük harcama" and not asked[0],
		"pahali insaat sorulmadi")
	_check(main._confirm_text.text.contains("bakiye") and main._confirm_detail.contains("Bakiye") and main._confirm_help.visible,
		"buyuk harcama sorusunda bakiye yok: " + main._confirm_text.text)
	main._close_confirm()
	sim.world().research.erase("rob_truss")
	if not had_wh:
		sim.world().ever_built.erase("warehouse")
	# Karartmaya tekerlek/kaydirma pencereyi kapatmaz.
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	main._info.gui_input.emit(wheel)
	_check(main._info.visible, "tekerlek bilgi penceresini kapatti")
	# Pencere acikken tekerlek ve parmak surukleme sahneyi yakinlastirmaz.
	var d0: float = main.view.dist
	main.view._unhandled_input(wheel)
	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = 2.0
	main.view._unhandled_input(pinch)
	_check(is_equal_approx(main.view.dist, d0), "pencere acikken sahne zoom yapti")
	# Sinirlar artik Lojistik ekraninda; depo sekmesi oraya yonlendirir.
	_check(main._comp_box.visible and _button_with(main._comp_box, "Sınırlar: Lojistik") != null, "depo sekmesi Lojistik'e yonlendirmiyor")
	# Guc ve Isi sekmesinde panel satirinin "+"si tasarimi acar; iptal ayni sekmeye doner.
	main._show_info_tab("enerji")
	var solar_btn: Button = null
	for qb in main._quick_buttons:
		if String(qb[1]) == "solar" and (qb[0] as Button).is_visible_in_tree():
			solar_btn = qb[0]
	_check(solar_btn != null and not solar_btn.disabled, "Guc sekmesinde panel + yok")
	if solar_btn != null:
		var n_before: int = sim.modules.size()
		solar_btn.pressed.emit()
		_check(main.design and main._open_group == main._group_of("solar") and not main._info.visible, "+ tasarimi acmadi")
		_check(sim.modules.size() == n_before and main._ops.is_empty(), "+ kendiliginden modul koydu")
		main._cancel_design()
		_check(not main.design and main._info.visible and main._info_tab == "enerji", "iptal Guc sekmesine donmedi")
	main._show_info_tab("uretim")
	_check(not main._prod_rows.is_empty(), "uretim sekmesi bos")
	_check_plus_in_menu()
	_check_night_shader()
	# Yakit ve O2 sekmesi: ayristirma/yakit modulleri burada, Uretim'de degil;
	# altinda yalniz su/gaz/yakit depolari, depo kurma dugmeleriyle.
	var in_prod := false
	for e in main._prod_rows:
		if String(e[1]) == "electrolyzer" and (main._info_pages["uretim"] as Control).is_ancestor_of(e[2]):
			in_prod = true
	_check(not in_prod, "elektroliz hala Uretim sekmesinde")
	var split_ok := false
	for e in main._prod_rows:
		if String(e[1]) == "refinery":
			split_ok = (main._info_pages["maden"] as Control).is_ancestor_of(e[2])
	_check(split_ok, "rafineri Maden sekmesinde degil")
	main._show_info_tab("maden")
	var mv: Dictionary = {}
	for v in main._store_views:
		if (main._info_pages["maden"] as Control).is_ancestor_of(v["box"]):
			mv = v
	for rid in (mv["rows"] as Dictionary).keys():
		_check(sim.capacity_of(rid) > 0 or sim.amount_of(rid) > 0, "Maden sekmesinde deposuz satir: " + String(rid))
	main._show_info_tab("kasa")
	main._do({ "type": "quick_build", "module": "docking" })
	main._refresh_info()
	var dc: Array = main._quick_counts.get("docking", [])
	_check(not dc.is_empty() and (dc[1] as Label).visible and (dc[1] as Label).text.begins_with("+"),
		"Kasa sekmesindeki dugmenin altinda insaat adedi yok")
	main._show_info_tab("yakit")
	var fv: Dictionary = {}
	for v in main._store_views:
		if (main._info_pages["yakit"] as Control).is_ancestor_of(v["box"]):
			fv = v
	_check(not fv.is_empty() and (fv["rows"] as Dictionary).has("water") and (fv["rows"] as Dictionary).has("o2")
		and not (fv["rows"] as Dictionary).has("struct"), "yakit sekmesinin depo listesi suzulmemis: %s" % str((fv.get("rows", {}) as Dictionary).keys()))
	var fq := false
	for e in main._quick_buttons:
		if String(e[1]) == "tank_water" and (fv["box"] as Control).is_ancestor_of(e[0]):
			fq = true
	_check(fq, "yakit sekmesinde su tanki kurma dugmesi yok")
	var el := false
	for e in main._prod_rows:
		if String(e[1]) == "electrolyzer" and (main._info_pages["yakit"] as Control).is_ancestor_of(e[2]):
			el = (e[2] as Control).visible
	_check(el, "yakit sekmesinde elektroliz satiri yok")
	# Metan Unitesi rafineri kurulana kadar gizli; sonra eksik girdisi kirmizi.
	var me_row: Array = []
	for e in main._prod_rows:
		if String(e[1]) == "methane_plant":
			me_row = e
	main._refresh_info()
	_check(not (me_row[2] as Control).visible, "metan satiri rafinerisiz gorunuyor")
	var had_ref: bool = sim.ever_built.get("refinery", false)
	var had_res := sim.research_level("itk_methane")
	sim.ever_built["refinery"] = true
	sim.research["itk_methane"] = 1
	main._refresh_info()
	var mt: String = (me_row[0] as RichTextLabel).text
	_check((me_row[2] as Control).visible and mt.contains("[color=#%s]" % main.C_DOT_BAD.to_html(false))
		and mt.contains("bu üste yok"), "metan satirinda kirmizi eksik girdi yok: " + mt)
	if not had_ref:
		sim.ever_built.erase("refinery")
	sim.research["itk_methane"] = had_res
	for e in main._prod_rows:
		_check(main.content.get_module(String(e[1])).tier == 1, "boy basina satir var: " + String(e[1]))
	main._show_info_tab("depo")
	main._close_info()
	_check(not main._info.visible, "bilgi penceresi kapanmadi")
	# Duran moduller: alt satira dokununca pencere; satira dokununca inceleme.
	var stop_m: Sim.StationModule = sim.modules[sim.modules.size() - 1]
	var keep_state := stop_m.state
	var keep_reason := stop_m.stall_reason
	stop_m.state = Sim.ModuleState.STALLED
	stop_m.stall_reason = Sim.StallReason.POWER
	main._refresh()
	_check(main._stalled_line.text.begins_with("1 modül durdu"), "durdu satiri yok: %s" % main._stalled_line.text)
	_tap(main._stalled_line)
	_check(main._stalled_popup.visible, "durdu satirina dokununca pencere acilmadi")
	var row := _button_with(main._stalled_list, main.content.get_module(stop_m.def_id).display_name)
	_check(row != null and row.text.contains("enerji yetmiyor"), "duran modul satiri yok")
	if row != null:
		row.pressed.emit()
	_check(not main._stalled_popup.visible and main._inspector.visible, "satira dokununca inceleme acilmadi")
	main._close_inspector()
	stop_m.state = keep_state
	stop_m.stall_reason = keep_reason
	main._refresh()
	var ctl: Sim.StationModule = null
	for m in sim.modules:
		if m.def_id == "control":
			ctl = m
	main._open_inspector(ctl.id)
	var fb := _button_with(main._inspect_actions, "Hazır Yakıt")
	_check(fb != null and fb == main._fuel_button, "kontrol modulunde hazir yakit dugmesi yok")
	main._refresh()
	_check(fb != null and not fb.disabled, "kredi hatti varken yakit dugmesi kapali")
	_check(_button_with(main._order_row.get_parent(), "Hazır Yakıt") == null, "hazir yakit hala alt panelde")
	main._close_inspector()
	main._refresh()
	sim.credits = 195000
	sim.step()
	main._refresh()
	# Yorunge: iticisiz baslangicta uyari; kontrol modulunde hedef irtifa.
	_check(main._status_text.contains("İtici yetmiyor") and main._status.get_child_count() > 0,
		"iticisiz istasyonda itici uyarisi yok: %s" % main._status_text)
	# Rozete dokununca nedeni ve "Göster" (yorunge sekmesi) acilir.
	var chip: Button = null
	for c in main._status.get_children():
		if (c as Button).text.contains("İtici yetmiyor"):
			chip = c
	if chip != null:
		chip.pressed.emit()
		_check(main._help.visible and main._help_text.text.contains("itici gerek") and main._help_go.visible, "uyari rozeti aciklama acmadi")
		main._help_go.pressed.emit()
		_check(not main._help.visible and main._info.visible and main._info_tab == "yorunge", "rozetin Goster dugmesi yorunge sekmesini acmadi")
		main._close_info()
	var root_m: Sim.StationModule = null
	for m in sim.modules:
		if main.content.get_module(m.def_id).is_root:
			root_m = m
	main._open_inspector(root_m.id)
	var upb := _button_with(main._inspect_actions, "▲ Hedef")
	_check(upb != null, "kontrol modulunde irtifa dugmesi yok")
	if upb != null:
		upb.pressed.emit()
	_check(sim.target_altitude == main.content.scenario.thrust_setpoint + main.content.scenario.setpoint_step,
		"hedef irtifa yukselmedi")
	main._close_inspector()
	main._refresh()
	# Titreme: shake_altitude ustunde yok, asagida artar; duraklatinca durur.
	var scen = main.content.scenario
	var keep_alt := sim.altitude
	var keep_speed: int = main._speed
	main._speed = 1
	sim.altitude = scen.shake_altitude + 1000
	_check(main._shake_strength() == 0.0, "esik ustunde titreme var")
	sim.altitude = (scen.shake_altitude + scen.deorbit_altitude) / 2
	var mid: float = main._shake_strength()
	sim.altitude = scen.deorbit_altitude + 1000
	var low: float = main._shake_strength()
	_check(mid > 0.3 and low > mid, "titreme irtifa dustukce artmiyor (%.2f, %.2f)" % [mid, low])
	main._sync_view()
	_check(main.view._shake > 0.0, "titreme gorunume gitmedi")
	main._speed = 0
	_check(main._shake_strength() == 0.0, "duraklatinca titreme surdu")
	main._speed = keep_speed
	sim.altitude = keep_alt
	main._sync_view()
	# Dusus: ana menu acilir, devam et gizlenir.
	sim.deorbited = true
	main._refresh()
	_check(main._main_menu.visible and not main._continue_button.visible, "dusen istasyonda oyun sonu menusu acilmadi")
	_check(main._continue_info.text.begins_with("İstasyon yörüngeden düştü"), "dusus mesaji yok")
	main._start_new_game()
	_check(not main.sim.deorbited and not main._main_menu.visible, "yeni oyun dususten temiz baslamadi")
	sim = main.sim
	var tr := ShipTraffic.new()
	tr.set_ports({ 7: { "xf": Transform3D.IDENTITY, "slots": [0, 1] } })
	tr.arrive(7, "cargo", true)
	_check(tr._active.has(7 * 2 + 1), "Dunya gemisi alt agiza gitmedi")
	tr.arrive(7, "cargo", true)
	_check(tr._active.has(7 * 2), "alt agiz doluyken Dunya gemisi ust agiza gitmedi")
	var tr2 := ShipTraffic.new()
	tr2.set_ports({ 7: { "xf": Transform3D.IDENTITY, "slots": [0, 1] } })
	tr2.arrive(7, "tanker", false)
	_check(tr2._active.has(7 * 2), "disaridan gelen gemi ust agiza gitmedi")
	tr.free()
	tr2.free()


## Insaat kutucugu ve sirasi: kutucuk suren insaati, liste sirayi ve eksik
## yapi taslarini gosterir; ▲▼ sirayi degistirir, kirmizi nokta eksigi acar.
func _check_builds() -> void:
	var sim: Sim = main.sim
	main._refresh()
	_check(not main._build_box.visible, "insaat yokken kutucuk gorunuyor")
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = 0
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "place", "x": 2, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "commit" })
	main._refresh()
	_check(main._build_box.visible and main._build_box.text.contains("Omurga") or main._build_box.text.contains(
		main.content.get_module("truss").short_name), "kutucuk suren insaati gostermiyor: %s" % main._build_box.text)
	main._open_builds()
	_check(main._builds.visible, "insaat listesi acilmadi")
	_check(main._builds_summary.text.begins_with("Eksik") and (main._builds_summary.text.contains("sipariş ver")
		or main._builds_summary.text.contains("otomatik")), "eksik yapi tasi ozeti ne yapilacagini soylemiyor: " + main._builds_summary.text)
	main._toggle_builds_total()
	_check(main._builds_detail.visible and main._builds_order.visible, "eksik listesi ve siparis dugmesi acilmadi")
	# Agirlik dokumu (docs/05, 2026-12-31 karar 6): iki omurganin 16 yapi elemani
	# tek kapsule sigmaz; ozet, tablo ve dugme kapsul sayisini ve tasimayi soyler.
	if not sim.auto_comp_buy:
		_check(main._builds_summary.text.contains("2 kapsül"), "ozet kapsul sayisini soylemiyor: " + main._builds_summary.text)
	_check(main._builds_bill.visible, "siparis dokumu tablosu acilmadi")
	var bill_cells := _texts(main._builds_bill)
	_check(bill_cells.has("kg") and bill_cells.has("taşıma ₢"), "dokum tablosunda agirlik ya da tasima sutunu yok: " + str(bill_cells))
	_check(bill_cells.has("320"), "dokum tablosu 16 yapi elemaninin agirligini (320 kg) gostermiyor: " + str(bill_cells))
	_check(main._builds_order.text.contains("2 kapsül"), "siparis dugmesi kapsul sayisini soylemiyor: " + main._builds_order.text)
	var orders_before: int = sim.orders.size()
	var q: Array = sim.build_queue()
	var second: Sim.StationModule = q[1]
	var up := _button_with(main._builds_list, "▲")
	_check(up != null and up.disabled, "ilk satirin yukari dugmesi acik")
	main._move_build(second.id, 0)
	_check(sim.build_queue()[0] == second, "liste sirayi degistirmedi")
	var last: Dictionary = main.replay.actions[main.replay.actions.size() - 1]
	_check(String((last["action"] as Dictionary)["type"]) == "build_priority", "sira degisikligi kayda girmedi")
	main._toggle_build_row(second.id)
	_check(_texts(main._builds_list).any(func(s: String) -> bool: return s.begins_with("Eksik:")),
		"kirmizi nokta eksik yapi taslarini acmadi")
	main._order_from_builds()
	main._refresh_builds()
	_check(main._builds_summary.text.begins_with("➶ Yapı taşları yolda"), "siparisten sonra ozet 'yolda' demiyor: " + main._builds_summary.text)
	_check(sim.orders.size() == orders_before + 2, "siparis dugmesi iki kapsul ismarlamadi (%d)" % (sim.orders.size() - orders_before))
	# Kasa: mal ve tasima ayri satir; tasimanin altinda sefer ve kilo.
	main._cash_key = ""
	main._refresh_cash()
	var cash_cells := _texts(main._cash_grid)
	_check(cash_cells.has("  Bileşen siparişi") and cash_cells.has("  Bileşen taşıması"),
		"kasada mal ve tasima ayri satir degil: " + str(cash_cells))
	_check(cash_cells.has("2 · 320 kg"), "kasada tasima satirinin altinda sefer ve kilo yok: " + str(cash_cells))
	# x: insaati siradan kaldirir; ustune baska modul bagliysa kaldirmaz.
	_check(_button_with(main._builds_list, "×") != null, "insaat satirinda x dugmesi yok")
	var outer0 := sim.module_at(2, 0)
	main._ask_cancel_build(outer0.id)
	_check(main._confirm.visible and sim.get_module(outer0.id) != null, "x onay sormadan kaldirdi")
	main._close_confirm()
	var inner := sim.module_at(1, 0)
	var outer := sim.module_at(2, 0)
	main._cancel_build(inner.id)
	_check(sim.get_module(inner.id) != null, "ustune modul bagli insaat kaldirildi")
	main._cancel_build(outer.id)
	_check(sim.get_module(outer.id) == null, "x insaati kaldirmadi")
	main._close_builds()
	_check(not main._builds.visible, "insaat listesi kapanmadi")
	# Bakim sekmesi: kilitli pay ve yuk getiren moduller.
	for m in sim.modules:
		if m.state == Sim.ModuleState.AWAITING or m.state == Sim.ModuleState.BUILDING:
			sim.apply_action({ "type": "remove", "module": m.id })
	sim.run_ticks(1)
	main._refresh()
	_check(sim.maint_need_pm() > 0 and main._work.text.contains("✚%"), "isgucu satirinda bakim payi yok: %s" % main._work.text)
	_check(not main._build_box.visible, "insaat yokken kutucuk gorunuyor")
	main._open_maint()
	_check(main._builds_tab == 1 and main._builds_tabs[1].button_pressed, "pencere bakim sekmesiyle acilmadi")
	_check(main._builds_tabs[1].text.begins_with("Bakım %"), "bakim sekmesinde pay yok: %s" % main._builds_tabs[1].text)
	var maint_texts := "|".join(_texts(main._builds_list))
	_check(maint_texts.contains("Bakıma kilitli iş gücü") and maint_texts.contains("×1"), "bakim sekmesi eksik: %s" % maint_texts)
	_check(not main._builds_supply.visible, "bakim sekmesinde yapi tasi ozeti gorunuyor")
	main._set_builds_tab(0)
	_check(main._builds_supply.visible and _label_with(main._builds_list, "Sırada inşaat yok"), "insaat sekmesine donulmedi")
	main._close_builds()


## Robot istasyonu: yapi taslari yokken "Robot üret" acik; tiklaninca robot
## siraya girer, faturasi eksik listesine eklenir, siparis dugmesi ismarlar.
func _check_robot_order() -> void:
	var sim: Sim = main.sim
	sim.apply_action({ "type": "place", "x": 1, "y": 0, "module": "truss" })
	sim.apply_action({ "type": "place", "x": 1, "y": 1, "module": "robot_station" })
	sim.apply_action({ "type": "commit" })
	var rs := sim.module_at(1, 1)
	_fill_until(func() -> bool: return rs.is_built())
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = 0
	main._open_inspector(rs.id)
	var b := _button_with(main._inspect_actions, "Robot üret")
	_check(b != null and not b.disabled, "yapi taslari yokken Robot uret kapali")
	if b == null:
		return
	b.pressed.emit()
	_check(sim.robots_queued == 1, "Robot uret robotu siraya almadi")
	_check(int(sim.shortfall().get("mech", 0)) > 0, "robot faturasi eksik listesine girmedi")
	_check(main._inspect_label.text.contains("Sırada 1 robot"), "denetci siradaki robotu soylemiyor")
	main._refresh()
	_check(main._build_box.visible and main._build_box.text.contains("Robot"), "kutucuk robot siparisini gostermiyor")
	main._open_builds()
	_check(main._builds_summary.text.begins_with("Eksik"), "robot eksigi listede yok")
	_check(_label_with(main._builds_list, main.SYM_ROBOT + " Robot ×"), "insaat listesinde robot satiri yok")
	main._on_order_pressed()
	_check(sim.shortfall().is_empty(), "siparis robotun eksigini ismarlamadi")
	main._close_builds()
	var made := sim.robots_built
	_fill_until(func() -> bool: return sim.robots_queued == 0)
	_check(sim.robots_built == made + 1, "siparisli robot uretilmedi")


func _label_with(root: Node, prefix: String) -> bool:
	for c in root.find_children("*", "Label", true, false):
		if (c as Label).text.begins_with(prefix):
			return true
	return false


## Depolari doldurarak kosul saglanana kadar ilerler (ust sinirli).
func _fill_until(cond: Callable) -> void:
	var sim: Sim = main.sim
	var guard := 0
	while not cond.call() and guard < 20000:
		for rid in ["struct", "mech", "elec"]:
			sim.store[rid] = sim.capacity_of(rid)
		sim.step()
		guard += 1


func _count(mid: String) -> String:
	return (main._menu_counts[mid] as Label).text


func _drive() -> void:
	# Yeni oyun kosuyu degistirir; sim ondan sonra alinir.
	_check_main_menu()
	_check_tutorial()
	_check_info_box()
	_check_map()
	main._start_new_game()
	_check_return()
	main._start_new_game()
	_check_unlocks()
	main._start_new_game()
	_check_auto_water()
	main._start_new_game()
	_check_builds()
	main._start_new_game()
	_check_work_rows()
	main._start_new_game()
	_check_robot_order()
	main._start_new_game()
	_check_science()
	main._start_new_game()
	_check_goals()
	main._start_new_game()
	_check_nea()
	main._start_new_game()
	_check_fillers()
	main._start_new_game()
	_check_rearrange()
	main._start_new_game()
	_check_rearrange_small()
	_check_numbers()
	main._start_new_game()    # iade denemesi (siparis, tick) temiz kosuya sizmasin    # haritadaki deneme (tick, yatirim) temiz kosuya sizmasin
	var sim: Sim = main.sim
	# 1) Oyun bos baslamaz: kontrol + en az bir dok hazir gelir.
	_check(sim.modules.size() == 2, "kontrol + dok ile baslanmadi")
	_check(sim.berth_total() >= 1, "baslangicta iskele yok")
	_check(sim.credits == main.content.scenario.start_credits, "baslangic butcesi konmadi")
	# Yeni oyunda bilesen ve su otomatik ismarlanir; bilgi kutusunda siparis
	# dugmeleri yalniz biri kapaliyken gorunur.
	_check(sim.auto_comp_buy and sim.auto_water, "yeni oyunda otomatik siparis kapali")
	# Isi satiri izlemede radyatorlerin bugunku atimini gosterir (bakim, bilim dahil).
	main._refresh()
	_check(main._heat.text.contains(" / " + main._kw(sim.heat_capacity)), "isi satiri gercek atimi gostermiyor: %s" % main._heat.text)
	main._refresh()
	_check(not main._hud_order_row.visible, "ikisi otomatikken bilgi kutusunda siparis dugmeleri var")
	main._toggle_auto_water()
	_check(not sim.auto_water and main._hud_order_row.visible, "oto su kapaninca siparis dugmeleri gorunmedi")
	_check(main._hud_water_button.visible and main._hud_order_button.visible == not sim.comp_auto_buys(), "otomatik olanin siparis dugmesi gorunuyor")
	main._toggle_auto_water()
	main._toggle_auto_comp()
	_check(not sim.auto_comp_buy and main._hud_order_row.visible, "oto bilesen kapaninca siparis dugmeleri gorunmedi")
	main._toggle_auto_comp()
	_check(sim.auto_comp_buy and not main._hud_order_row.visible, "oto bilesen geri acilmadi")
	# Onceki denemenin ussunden farkli yerlesim: birlestirme oyunda sonraki
	# karede biter (testte kare islenmez).
	_finish_merge()
	_check(_station_surfaces() > 0, "3D sahnede baslangic modulleri yok")
	# Ayni dokun iki agzinda iki siparis kapsulu: teslim eden kalkar, bosaltan
	# kalir (agiz sirasi degil, siparis belirler).
	var tr = main.view._traffic
	var by_dock := {}
	for key in tr._ports.keys():
		var dk := int(tr._ports[key]["dock"])
		by_dock[dk] = (by_dock.get(dk, []) as Array) + [key]
	for dk in by_dock.keys():
		var ports: Array = by_dock[dk]
		if ports.size() < 2:
			continue
		ports.sort()
		tr.clear()
		tr._spawn(ports[0], "tanker", 3, -1.0, { "order": 9001 })
		tr._spawn(ports[1], "cargo", 3, -1.0, { "order": 9002 })
		tr.set_busy({ dk: 1 }, { 9002: true })
		_check(not tr._must_stay(tr._active[ports[0]]), "teslim eden kapsul dokta kaldi")
		_check(tr._must_stay(tr._active[ports[1]]), "bosaltan kapsul doktan kalkti")
		tr.clear()
		tr.set_busy({}, {})
		break
	# Ekranin ortasi sahnedir (arayuz ogesi degil); bilgi kutusu arayuzdur.
	# (Testte pencere kucuk, bilgi kutusu ortayi kaplayabilir: kutunun sagi.)
	var vr: Vector2 = main.get_viewport().get_visible_rect().size
	var mid := Vector2((main._station_body.get_global_rect().end.x + vr.x) * 0.5, vr.y * 0.4)
	if main._ui_hit(mid):
		_dump_hits(main._ui, mid, 0)
	_check(not main._ui_hit(mid), "ekranin ortasi arayuz sayiliyor: sahneye dokunulamaz")
	_check(main._ui_hit(main._station_body.get_global_rect().get_center()), "bilgi kutusu arayuz sayilmiyor")
	_check_glyphs()

	# 2) Tasarim modu: taslak yalnizca kopyada, gercek kosu degismez.
	var base_actions: int = main.replay.actions.size()    # yeni oyunun otomatik siparis anahtarlari
	main._enter_design()
	_check(main.design, "tasarim moduna girilmedi")
	_check_palette()
	main._set_tool("truss")
	var cells: Array = main._valid_cells()
	_check(not cells.is_empty(), "omurga icin gecerli hucre yok")
	_check(cells.has(Vector2i(1, 0)), "kontrolun dogusu gecerli hucre olmali")
	main._on_cell_tapped(Vector2i(1, 0))
	_check(main._draft.modules.size() == 3, "dokunus taslak eklemedi")
	_check(sim.modules.size() == 2, "taslak gercek kosuya sizdi")
	main._on_cell_tapped(Vector2i(1, 0))
	_check(main._draft.modules.size() == 3, "dolu hucreye ikinci taslak eklendi")
	main._refresh_menu_counts()
	_check(_count("truss") == "(+1)", "ilk omurga taslagi (+1) degil: %s" % _count("truss"))
	_check(main._count_text(1, 1, 0) == "(1 +1)" and main._count_text(2, 0, 1) == "(2 −1)",
		"sayi bicimi yanlis")

	# 3) Gecersiz hucre reddedilir (usse bitisik degil).
	main._on_cell_tapped(Vector2i(5, 5))
	_check(main._draft.modules.size() == 3, "bitisik olmayan hucreye taslak eklendi")

	# 4) Geri al / yinele
	main._design_undo()
	_check(main._draft.modules.size() == 2, "geri al taslagi kaldirmadi")
	main._design_redo()
	_check(main._draft.modules.size() == 3, "yinele taslagi geri getirmedi")

	# 5) Sok araci: taslak sokulebilir, kok sokulemez.
	main._set_tool("remove")
	main._on_cell_tapped(Vector2i(0, 0))
	_check(main._draft.get_module(1) != null, "kok modul sokuldu")
	main._on_cell_tapped(Vector2i(1, 0))
	_check(main._draft.modules.size() == 2, "taslak sokulmedi")
	main._design_undo()
	# Bitisik her hucre gecerli: omurganin dogusu da (eski port kurali yok).
	main._set_tool("solar")
	main._on_cell_tapped(Vector2i(2, 0))
	_check(main._draft.module_at(2, 0) != null, "bitisik hucreye panel konamadi")
	main._set_tool("remove")
	main._on_cell_tapped(Vector2i(1, 0))
	_check(main._draft.module_at(1, 0) != null, "ussu bolen omurga sokuldu")
	main._design_undo()
	_check(main._draft.modules.size() == 3, "geri al panel taslagini kaldirmadi")

	# 6) ✗ degisiklik varken once sorar; "Vazgec" tasarimda birakir, "Evet, at"
	#    hicbir seyi kosuya ya da replay'e yazmadan cikar.
	main._cancel_design()
	_check(main.design, "degisiklik varken ✗ sormadan cikti")
	_check(main._confirm.visible, "degisiklik varken onay acilmadi")
	main._close_confirm()
	_check(main.design and main._draft.modules.size() == 3, "Vazgec taslagi bozdu")
	main._cancel_design()
	main._discard_design()
	_check(not main.design, "iptal tasarim modundan cikarmadi")
	_check(not main._confirm.visible, "cikinca onay acik kaldi")
	_check(sim.modules.size() == 2, "iptal edilen taslak kosuya yazildi")
	_check(main.replay.actions.size() == base_actions, "iptal replay'e yazdi")
	# Degisiklik yoksa ✗ sormadan cikar.
	main._enter_design()
	main._cancel_design()
	_check(not main.design and not main._confirm.visible, "degisiklik yokken ✗ sordu")

	# 6b) Tasarim modu oyunu durdurur, cikista onceki hiz geri gelir.
	main._on_speed_selected(2)
	main._enter_design()
	_check(main._speed == 0, "tasarim modu oyunu durdurmadi")
	main._on_speed_selected(1)
	_check(main._speed == 0, "tasarim modunda hiz degisti")
	main._cancel_design()
	_check(main._speed == 2, "tasarimdan cikinca hiz geri gelmedi")
	main._on_speed_selected(0)

	# 7) Kabul: taslak kosuya uygulanir ve insaat onaylanir (malzeme kuyrugu).
	main._enter_design()
	main._set_tool("truss")
	main._on_cell_tapped(Vector2i(1, 0))
	var struct_before: int = sim.amount_of("struct")
	main._accept_design()
	_check(not main.design, "kabul tasarim modundan cikarmadi")
	_check(sim.modules.size() == 3, "kabul taslagi uygulamadi")
	_check(sim.get_module(3).state == Sim.ModuleState.AWAITING, "kabulden sonra malzeme kuyruguna girmedi")
	_check(main.replay.actions.size() == base_actions + 2, "kabul replay'e attach + commit yazmadi: %d" % main.replay.actions.size())

	# 8) Malzeme varsa insaat baslar ve fatura stoktan duser.
	sim.step()
	_check(sim.get_module(3).state == Sim.ModuleState.BUILDING, "malzeme varken insaat baslamadi")
	_check(sim.amount_of("struct") < struct_before, "insaat malzeme harcamadi")
	# Insaattaki modul hayalet (yari saydam) olarak ayrica cizilir.
	main._sync_view()
	_check(main.view._modules_root.get_child_count() >= 2, "3D sahne insaattaki modulu gostermiyor")

	# 9) Siparis planlayici depo boslugu ve roket kapasitesine uymali.
	for big in main._plan_block_orders():
		_check(main.content.order_launch(big) <= sim.supplier_payload(main._block_supplier()),
			"planlanan siparis roket kapasitesini asiyor")

	# 10) Siparis kredi harcar ve transit suresi sonunda iner.
	var credits_before: int = sim.credits
	main._do({ "type": "order", "supplier": "earth", "items": { "struct": 10 } })
	_check(sim.credits < credits_before, "siparis kredi harcamadi")
	var arrived_struct: int = sim.amount_of("struct")
	for _i in main.content.get_supplier("earth").transit_ticks + main.content.scenario.capsule_dock_ticks + 2:
		sim.step()
	_check(sim.amount_of("struct") > arrived_struct, "siparis transit sonunda inmedi")
	_check_alarm(sim)

	# 11) Hiz: duraklat / 1x / 2x / 4x — duraklatmak tick'i (skor saatini) durdurur.
	_check(main.TICK_RATES == [0.0, 1.0 / 6.0, 2.0, 4.0, 8.0, 32.0, 128.0, 360.0, 1440.0, 10080.0], "hiz secenekleri beklenen degil")
	_check(main.SPEED_LABELS.size() == main.TICK_RATES.size(), "her hizin adi yok")
	_check(main._speed_items.size() == main.TICK_RATES.size() - 1, "her hiz icin menu satiri yok")
	# Duraklat ayri dugme; hiz dugmesi menuyu acar, menuden secilen hiz kalir.
	main._on_speed_selected(0)
	main._refresh_speed_buttons()
	_check(main._pause_button.button_pressed, "duraklat dugmesi basili degil")
	main._speed_button.pressed.emit()
	_check(main._speed_menu.visible and main._menu_shade.visible, "hiz menusu acilmadi")
	main._speed_items[1].pressed.emit()
	_check(main._speed == 2 and not main._speed_menu.visible, "menuden 2x secilmedi ya da menu kapanmadi")
	_check(main._speed_button.text.begins_with("12×") and not main._pause_button.button_pressed, "hiz dugmesi secili hizi yazmiyor")
	main._pause_button.pressed.emit()
	_check(main._speed == 0, "duraklat calismadi")
	main._pause_button.pressed.emit()
	_check(main._speed == 2, "surdur son hiza donmedi")
	main._speed_button.pressed.emit()
	main._on_shade_input(_tap_event())
	_check(not main._speed_menu.visible, "menu disina dokunus hiz menusunu kapatmadi")
	main._on_speed_selected(0)

	# 12) Izleme modunda module dokunmak bilgi panelini acar.
	main._on_cell_tapped(Vector2i(0, 0))
	_check(main._inspector.visible, "module dokununca bilgi paneli acilmadi")
	main._on_cell_tapped(Vector2i(9, 9))
	_check(not main._inspector.visible, "bos hucreye dokununca bilgi paneli kapanmadi")

	# 13) Kayit / yukleme. Gercek kayitlara dokunmamak icin ayri bir yol kullanilir.
	var path := "user://test_saves/smoke.json"
	var mark: String = sim.fingerprint()
	var actions: int = main.replay.actions.size()
	_check(SaveGame.write(path, SaveGame.capture(sim, main.replay)) == "", "kayit yazilamadi")
	main._do({ "type": "order", "supplier": "earth", "items": { "struct": 5 } })
	sim.run_ticks(30)
	main._load_from(path)
	_check(main.sim.fingerprint() == mark, "yuklenen durum kaydedilenden farkli")
	_check(main.replay.actions.size() == actions, "yuklenen eylem listesi farkli")
	_check(main.replay.verifiable, "ayni icerikle yuklenen kosu dogrulanamaz sayildi")
	_check(main._speed == 0, "yukleme sonrasi oyun duraklatilmadi")
	main._ask("Baslik", "metin", "Tamam", func() -> void: main._toast_msg("onaylandi"))
	main._on_confirm_ok()
	_check(not main._confirm.visible and main._toast.text == "onaylandi", "onay penceresi eylemi calistirmadi")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path.get_base_dir())


## Birlestirilmis istasyon aginin yuzey sayisi (malzeme basina bir yuzey).
## Bekleyen birlestirmeyi bitirir (testte kare islenmez; oyunda _process yapar).
func _finish_merge() -> void:
	var guard := 0
	while not main.view._merge_job.is_empty() and guard < 5000:
		main.view._step_merge()
		guard += 1


func _station_surfaces() -> int:
	for c in main.view._modules_root.get_children():
		if c.name == "Istasyon" and c is MeshInstance3D and c.mesh != null:
			return c.mesh.get_surface_count()
	return 0


## Tam dokunus: bas ve birak. Basmak tek basina bir sey acmamali.
func _tap(c: Control) -> void:
	var before := [main._info.visible, main._help.visible, main._stalled_popup.visible]
	c.gui_input.emit(_tap_event())
	_check(before == [main._info.visible, main._help.visible, main._stalled_popup.visible], "basar basmaz pencere acildi")
	var up := _tap_event()
	up.pressed = false
	c.gui_input.emit(up)


func _tap_event() -> InputEventMouseButton:
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	return tap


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


## Lojistik ekrani (docs/11 §3): kural ekle/degistir, danisman, tasiyici tahsisi.
## Kizakta yukseltme (docs/11 G14): Safak'taki tanker panelden bos kizaga
## cekilip buyuk govdeye gecer; kizak paneli yukseltmeyi gosterir.
func _check_refit(main: Node, sim: Sim, slip: Sim.StationModule) -> void:
	var ws := sim.spawn_ship_from_earth("tanker")
	_check(ws != null, "tanker yok")
	if ws == null:
		return
	sim.research["mal_composite"] = 1
	var guard := 0
	while (ws.state == Sim.ShipState.TRANSIT or ws.at != 0) and guard < 20000:
		sim.step()
		guard += 1
	_check(sim.ship_variant(ws) == "mk1", "tanker kucuk degil")
	main._show_ship(ws.id)
	main._refresh_map()
	var b: Button = null
	for c in main._map_extra.find_children("*", "Button", true, false):
		if (c as Button).text.begins_with("Yükselt: Büyük Tanker"):
			b = c
	_check(b != null, "tankerde buyuk govde yukseltmesi yok: %s" % str(main._map_extra.find_children("*", "Button", true, false).map(func(c: Node) -> String: return (c as Button).text)))
	if b == null:
		main._close_map()
		return
	b.pressed.emit()
	_check(ws.slipway == slip.id and not ws.refit.is_empty() and sim.ship_variant(ws) == "mk2",
		"yukseltme gemiyi kizaga cekmedi")
	main._close_map()
	main._open_inspector(slip.id)
	main._refresh()
	_check(_button_with(main._inspect_actions, "Yükseltmeyi iptal et") != null, "kizakta yukseltmeyi iptal dugmesi yok")
	_check(main._inspect_label.text.contains("yükseltme"), "kizak yukseltmeyi soylemiyor: " + main._inspect_label.text)
	sim.apply_action({ "type": "cancel_ship", "ship": ws.id })
	_check(ws.slipway == 0 and sim.ship_variant(ws) == "mk1", "yukseltme iptali eski surume donmedi")
	main._close_inspector()


## Madende Yorunge yerine Asteroit sekmesi; Maden ve Depo sayfalarinda bu
## asteroitten cikmayan maddelerin modulleri gizli.
func _check_rock_pages(main: Node, o: Sim) -> void:
	var t = main.content.get_target(o.site)
	var metal: int = t.metal_permille
	var nickel: int = t.nickel_permille
	var pgm: int = t.pgm_permille
	var ree: int = t.ree_permille
	t.metal_permille = 0
	t.nickel_permille = 0
	t.pgm_permille = 0
	t.ree_permille = 0
	main._open_info("yorunge")
	_check(main._info_tab_buttons["yorunge"].text == "Asteroit", "madende sekme adi Asteroit degil")
	_check(main._rock_card.visible and not main._orbit_summary.is_visible_in_tree(), "asteroit karti yok ya da yorunge karti acik")
	_check(_grid_has(main._rock_grid, "Karbon") and not _grid_has(main._rock_grid, "Demir") and not _grid_has(main._rock_grid, "Nikel"),
		"asteroit bilesimi yanlis")
	_check(main._rock_none.visible and main._rock_none.text.contains(main._res_name("pgm")), "cikmayanlar yazilmadi")
	for base in ["metal_refinery", "pgm_refinery", "ree_refinery", "metal_silo"]:
		_check(main._rock_hides(base, o), "ise yaramayan modul gizlenmedi: " + base)
	for base in ["refinery", "regolith_silo", "carbon_silo"]:
		_check(not main._rock_hides(base, o), "gereken modul gizlendi: " + base)
	var shown := func() -> Array:
		var out: Array = []
		for g in main._store_groups(o):
			out.append_array(g["rids"])
		return out
	_check(not (shown.call() as Array).has("pgm") and (shown.call() as Array).has("carbon"), "depo cubuklari suzulmedi")
	o.store["pgm"] = 10
	_check((shown.call() as Array).has("pgm") and not main._rock_hides("pgm_refinery", o), "stoktaki madde gizlendi")
	o.store["pgm"] = 0
	_check(not main._rock_hides("metal_silo", main.sim), "Safak'ta modul gizlendi")
	# Tasarim menusu (Akin, 2026-12-29): cikmayan maddenin modulleri (buyuk
	# boylari dahil) menude yok ve kurulamaz; yakit deposu ve otekiler durur.
	_check(main.st() == o, "deneme: asteroit odakta degil")
	var tool0: String = main._tool
	var store_gid: String = main._group_of("metal_silo")
	var choice0: String = main._group_choice[store_gid]
	# Kilitler acilir ki engel yalniz kaya kurali olsun: madde cikan asteroitte
	# hepsi menudedir, cikmayanda hicbiri.
	var metal_bases := ["metal_refinery", "pgm_refinery", "ree_refinery", "metal_silo"]
	# Fabrikalar madende hic kurulmaz (Akin, 2026-12-29: "madenlerde fabrika da
	# olmasin, sadece rafineri olsun"); kilitleri onlarin da acilir.
	var factory_bases := ["composite_shop", "foundry", "machine_shop", "electronics_fab"]
	# Regolit madende kalir (Akin, 2026-12-29: "Rafine etmeden regolit usse
	# gelemez"): onu isleyen aileler ve Regolit Silosu yalniz maden menusunde.
	var regolith_bases := ["refinery", "metal_refinery", "pgm_refinery", "ree_refinery", "regolith_silo"]
	var w: Sim = o.world()
	var research0: Dictionary = w.research.duplicate()
	var built0: Dictionary = w.ever_built.duplicate()
	for base in metal_bases + factory_bases + regolith_bases:
		for mid in main._family(base):
			var md: ContentDb.ModuleDef = main.content.get_module(String(mid))
			for nid: String in [md.requires_research, md.nea_research]:
				if nid != "":
					w.research[nid] = maxi(int(w.research.get(nid, 0)), 1)
			if md.requires_anywhere != "":
				w.ever_built[md.requires_anywhere] = true
	w._effects_valid = false
	t.metal_permille = 300
	t.nickel_permille = 30
	t.pgm_permille = 2
	t.ree_permille = 5
	main._filter_palette()
	for base in metal_bases:
		for mid in main._family(base):
			_check(o.module_unlocked(String(mid)) and main._menu_ok(String(mid), o) and bool(main._palette_ok.get(String(mid), false)),
				"madde cikan asteroitte modul menude degil: %s" % mid)
	for base in factory_bases:
		for mid in main._family(base):
			_check(o.module_unlocked(String(mid)) and not main._menu_ok(String(mid), o) and not bool(main._palette_ok.get(String(mid), false))
				and not (main._palette_buttons[String(mid)] as Control).visible, "fabrika maden menusunde: %s" % mid)
			_check(o.quick_block(String(mid)) == Sim.PlaceError.SITE, "fabrika madende kurulabiliyor: %s" % mid)
			_check(main._menu_ok(String(mid), main.sim), "fabrika Safak'in menusunde degil: %s" % mid)
		_check(not main._family_in_menu(base), "madende fabrikaya '+' cikiyor: %s" % base)
	for base in regolith_bases:
		for mid in main._family(base):
			_check(o.module_unlocked(String(mid)) and main._menu_ok(String(mid), o) and bool(main._palette_ok.get(String(mid), false)),
				"regolit modulu maden menusunde degil: %s" % mid)
			_check(main.sim.module_unlocked(String(mid)) and not main._menu_ok(String(mid), main.sim)
				and main.sim.quick_block(String(mid)) == Sim.PlaceError.SITE, "regolit modulu Safak'in menusunde: %s" % mid)
	for mid in main._family("metal_silo"):
		_check(main._menu_ok(String(mid), main.sim) and main._menu_ok(String(mid), o), "Metal silosu bir menude yok: %s" % mid)
	_check(not main.BRING_CHOICES.has("regolith") and main.BRING_CHOICES.has("carbon") and main.BRING_CHOICES.has("iron")
		and main.BRING_CHOICES.has("nickel"), "manifestoda regolit secenegi var ya da metaller yok")
	_check(not main.LOGI_GROUP_NAMES.has("raw") and not Sim.LIMIT_GROUPS.has("raw"), "lojistikte kalkan ham madde grubu duruyor")
	for g in Sim.LIMIT_GROUP_ORDER:
		_check(main.LOGI_GROUP_NAMES.has(g), "lojistik grubunun adi yok: %s" % g)
	t.metal_permille = 0
	t.nickel_permille = 0
	t.pgm_permille = 0
	t.ree_permille = 0
	main._tool = "metal_silo"
	main._group_choice[store_gid] = "metal_silo"
	main._filter_palette()
	for base in metal_bases:
		for mid in main._family(base):
			_check(not main._menu_ok(String(mid), o) and not bool(main._palette_ok.get(String(mid), false))
				and not (main._palette_buttons[String(mid)] as Control).visible, "cikmayan maddenin modulu menude: %s" % mid)
			_check(o.quick_block(String(mid)) == Sim.PlaceError.SITE, "cikmayan maddenin modulu kurulabiliyor: %s" % mid)
		_check(not main._family_in_menu(base), "cikmayan maddenin modulune '+' cikiyor: %s" % base)
	for mid in ["tank_cryo", "tank_water", "regolith_silo", "carbon_silo", "warehouse", "refinery"]:
		_check(o.quick_block(mid) != Sim.PlaceError.SITE and not o.rock_useless(mid), "gereken modul madende kurulamiyor: %s" % mid)
	_check(bool(main._palette_ok.get("tank_cryo", false)) == main._menu_ok("tank_cryo", o), "yakit deposunun menu kurali ayrisiyor")
	_check(main._tool != "metal_silo" and String(main._group_choice[store_gid]) != "metal_silo",
		"menude olmayan metal silosu secili kaldi: %s / %s" % [main._tool, main._group_choice[store_gid]])
	t.metal_permille = 300
	t.nickel_permille = 30
	_check(not main._rock_hides("metal_refinery", o) and not main._rock_hides("metal_silo", o), "metalli asteroitte modul gizlendi")
	# Metal cikan asteroitte kural engel degil (kilit ayri bir konu).
	_check(o.quick_block("metal_silo") != Sim.PlaceError.SITE and o.quick_block("metal_refinery") != Sim.PlaceError.SITE
		and o.quick_block("pgm_refinery") == Sim.PlaceError.SITE, "metalli (PGM'siz) asteroitte kaya kurali yanlis")
	main._tool = tool0
	main._group_choice[store_gid] = choice0
	w.research = research0
	w.ever_built = built0
	w._effects_valid = false
	main._close_info()
	# Neden kurulamadigi (taslakta) cikmayan maddenin adiyla yazar.
	t.metal_permille = 0
	t.nickel_permille = 0
	main._enter_design()
	var why: String = main._why_not(Vector2i(50, 50), "metal_silo")
	_check(why.contains("çıkmıyor") and why.contains(main._res_name("iron")), "neden kurulamadigi yazmiyor: %s" % why)
	main._cancel_design()
	_check(not main.design, "deneme: tasarimdan cikilamadi")
	t.metal_permille = metal
	t.nickel_permille = nickel
	t.pgm_permille = pgm
	t.ree_permille = ree
	main._filter_palette()


func _check_logistics(main: Node, sim: Sim) -> void:
	_check(main._logi_button.visible, "asteroit varken Lojistik dugmesi yok")
	var tk := sim.spawn_ship_from_earth("tanker")
	tk.state = Sim.ShipState.WAITING
	main._open_logistics()
	_check(main._logi.visible, "Lojistik acilmadi")
	main._refresh_logistics()
	var all := "\n".join(_all_texts(main._logi_list))
	var tabs := "\n".join(_all_texts(main._logi_tabs))
	_check(tabs.contains(main._station_name(1)) and tabs.contains("Tüm madenler") and tabs.contains("Gemiler"), "Lojistik sekmeleri eksik: " + tabs)
	_check(main._logi_tab == "s0" and main._logi_title.text.contains(main._station_name(0)), "Lojistik bakilan istasyonda acilmadi")
	_check(not all.contains(main._station_name(1)), "Safak sekmesinde maden de gorunuyor")
	main._show_logi_tab("s1")
	_check(main._logi_title.text.contains(main._station_name(1)) and _button_with(main._logi_list, "Ortak sınırları ayarla") != null,
		"maden sekmesi ortak sinira yonlendirmiyor")
	main._show_logi_tab("all")
	# Yeni asteroitte yalniz Capa'nin deposu: yakit grubu var, su yok.
	var o: Sim = sim.outposts[0]
	var fuel_row: Array = []
	var water_row: Array = []
	for r in main._logi_rows:
		if int(r[0]) == -1 and String(r[1]) == "fuel":
			fuel_row = r
		if int(r[0]) == -1 and String(r[1]) == "water":
			water_row = r
	_check(not fuel_row.is_empty(), "asteroitte yakit grubu yok")
	_check(water_row.is_empty(), "deposu olmayan su grubu asteroitte")
	# Cubugu surukle: asteroitin yakit en azi grup siniri olur.
	if not fuel_row.is_empty():
		var bar = fuel_row[4]
		bar.size = Vector2(400, 40)
		# Kural dugmeleri kartta gizli durur; "Kurallar" acar. Madende iki kural:
		# Safak'tan iste (mavi) ve Safak'a gonder (mor).
		var tog: Dictionary = fuel_row[7]
		var say: Dictionary = fuel_row[6]
		_check(_button_with(main._logi_list, "Kurallar ▾") != null, "kartta Kurallar dugmesi yok")
		_check(tog.has("buy") and tog.has("sell") and not tog.has("req"), "maden kural dugmeleri: %s" % str(tog.keys()))
		_check(not (tog["buy"] as Button).is_visible_in_tree(), "kural dugmeleri kapali kartta gorunuyor")
		main._logi_toggle_open("all|fuel")
		_check((tog["buy"] as Button).is_visible_in_tree() and (tog["buy"] as Button).text.contains("Şafak'tan iste")
			and (tog["sell"] as Button).text.contains("Şafak'a gönder"), "acilan kartta kural dugmeleri yok")
		_check(_button_with(main._logi_list, "Kurallar ▴") != null, "acik kartin dugmesi kapat demiyor")
		_check(bar.c_lo == bar.C_REQ and bar.c_hi == bar.C_SEND, "maden cizgileri mavi ve mor degil")
		# Dugme kurali acar ve kapatir: kapali kuralin cizgisi yok, acilinca eski yerine doner.
		if not bar.is_on("buy"):
			(tog["buy"] as Button).pressed.emit()
		var was: int = bar.buy
		_check(bar.is_on("buy") and was > 0 and (say["buy"] as Label).visible and (tog["buy"] as Button).button_pressed
			and (tog["buy"] as Button).text.begins_with("☑"), "Safak'tan iste acik gorunmuyor")
		(tog["buy"] as Button).pressed.emit()
		_check(not bar.is_on("buy") and not (say["buy"] as Label).visible and not (tog["buy"] as Button).button_pressed
			and int(sim.outpost_limits["fuel"][0]) == 0, "kural dugmesi kapatmadi: %s" % str(sim.outpost_limits))
		_check(not bar._lines().any(func(e: Array) -> bool: return e[0] == "buy"), "kapali kuralin cizgisi tutulabiliyor")
		(tog["buy"] as Button).pressed.emit()
		_check(bar.is_on("buy") and bar.buy == was, "acilan kural eski yerine donmedi: %d / %d" % [bar.buy, was])
		main._logi_toggle_open("all|fuel")
		_check(not (tog["buy"] as Button).is_visible_in_tree(), "Kurallar ikinci basista kapanmadi")
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.position = Vector2(bar._x_of(bar.buy), 4)
		bar._gui_input(press)
		# Surukleme cubugun disinda (cok asagida) da birakilana kadar surer.
		var to_global: Transform2D = bar.get_global_transform_with_canvas()
		var mv := InputEventMouseMotion.new()
		for x in [120.0, 160.0, 200.0]:
			mv.position = to_global * Vector2(x, 300)
			bar._input(mv)
		_check(bar.dragging == "buy" and bar.buy == 50, "surukleme cubuk disinda devam etmedi: %d" % bar.buy)
		var rel := InputEventMouseButton.new()
		rel.button_index = MOUSE_BUTTON_LEFT
		rel.pressed = false
		rel.position = mv.position
		bar._input(rel)
		_check(bar.dragging == "", "birakinca surukleme bitmedi")
		_check(sim.outpost_limits.has("fuel") and int(sim.outpost_limits["fuel"][0]) == 50 and o.limits.is_empty(),
			"surukleme ortak maden yakit sinirini koymadi: %s" % str(sim.outpost_limits))
		_check(o.fluid_buy_pct("propellant") == 50, "grup siniri kapsul esigine yansimadi")
		# Cizgiden uzak dokunus: en yakin cizgi oraya atlar ve surukleme baslar.
		press.position = Vector2(20, 4)
		bar._gui_input(press)
		_check(bar.dragging == "buy" and bar.buy == 5, "uzak dokunusta cizgi atlamadi: %d" % bar.buy)
		rel.position = to_global * Vector2(20, 4)
		bar._input(rel)
	# Tek kaynaga ayri sinir, sonra ortak sinira donus.
	main._logi_own(-1, "propellant", true, "fuel")
	_check(sim.outpost_limits.has("r:propellant"), "ayri sinir konmadi")
	main._logi_own(-1, "propellant", false, "fuel")
	_check(not sim.outpost_limits.has("r:propellant"), "ortak sinira donulmedi")
	# Istasyona ayri ayar: ortak sinirlar kopyalanir, istasyonun kendi cubuklari cikar.
	sim.apply_action({ "type": "own_limits", "station": 1, "on": true })
	_check(o.limits_own and o.limits.has("fuel"), "ayri ayar ortak sinirlari kopyalamadi")
	main._show_logi_tab("s1")
	var own_row := false
	for r in main._logi_rows:
		if int(r[0]) == 1 and String(r[1]) == "fuel":
			own_row = true
	_check(own_row, "ayri ayarli istasyonun cubugu yok")
	sim.apply_action({ "type": "own_limits", "station": 1, "on": false })
	_check(not o.limits_own and o.limits.is_empty(), "ortak ayara donulmedi")
	# Otomatik tasiyici kutusu.
	main._show_logi_tab("ships")
	var cb: CheckBox = null
	for c in main._logi_list.find_children("*", "CheckBox", true, false):
		if c is CheckBox and (c as CheckBox).text.begins_with("İstasyon emirlerini"):
			cb = c
	_check(cb != null, "otomatik uygula kutusu yok")
	if cb != null:
		cb.toggled.emit(true)
		_check(tk.auto, "otomatik uygula acilmadi")
		cb.toggled.emit(false)
		_check(not tk.auto, "otomatik uygula kapanmadi")
	# Karbon deposu kurulunca Safak'ta islenmis malzeme grubu cikar.
	sim._spawn_built("carbon_silo", 12, 12)
	sim._recalc_station()
	sim.store["carbon"] = 100000
	main._show_logi_tab("s0")
	var made := false
	var made_row: Array = []
	for r in main._logi_rows:
		if int(r[0]) == 0 and String(r[1]) == "made":
			made = true
			made_row = r
	_check(made, "Safak'ta islenmis malzeme grubu yok")
	# Safak'in kural dugmeleri: Dunya'ya sat (yesil) ve Madenlerden iste (mavi)
	# varsayilan yerde acilir, hicbiri acik degilken ozet "kural yok" der.
	if made:
		var mbar = made_row[4]
		var mt: Dictionary = made_row[7]
		_check(mt.has("req") and mt.has("sell") and (mt["sell"] as Button).text.contains("Dünya'ya sat")
			and (mt["req"] as Button).text.contains("Madenlerden iste"), "Safak kural dugmeleri: %s" % str(mt.keys()))
		_check(mbar.c_lo == mbar.C_BUY and mbar.c_hi == mbar.C_SELL, "Safak cizgileri turuncu ve yesil degil")
		_check((made_row[6]["none"] as Label).visible and mbar._lines().is_empty() and not mbar.has_meta("own_drag"),
			"kuralsiz cubukta cizgi var")
		(mt["sell"] as Button).pressed.emit()
		_check(sim.limits.has("made") and int(sim.limits["made"][1]) == 80 and mbar.is_on("sell")
			and (made_row[6]["sell"] as Label).text.contains("%80") and not (made_row[6]["none"] as Label).visible,
			"Dunya'ya sat dugmesi satis cizgisini koymadi: %s" % str(sim.limits))
		(mt["req"] as Button).pressed.emit()
		_check(sim.req_pct("carbon") == 60 and mbar._lines().size() == 2 and mbar.has_meta("own_drag"),
			"Madenlerden iste dugmesi: %d" % sim.req_pct("carbon"))
		(mt["sell"] as Button).pressed.emit()
		(mt["req"] as Button).pressed.emit()
		_check(int(sim.limits["made"][1]) == 100 and sim.req_pct("carbon") == 0 and mbar._lines().is_empty(),
			"kurallar kapanmadi: %s" % str(sim.limits))
		sim.apply_action({ "type": "set_limit", "key": "made", "clear": true })
	sim.apply_action({ "type": "set_limit", "key": "made", "min": 0, "max": 50 })
	sim.store["carbon"] = sim.capacity_of("carbon") * 3 / 4
	_check(sim.sellable("carbon") == sim.capacity_of("carbon") / 4, "en cok ustu satilabilir sayilmadi: %d" % sim.sellable("carbon"))
	sim.apply_action({ "type": "set_limit", "key": "made", "clear": true })
	_check(_all_texts(main._logi_list).has("Alıcı çağır"), "alici cagir dugmesi yok")
	_check(main._cash_label("sale:carbon") == "Satış: " + main._res_name("carbon"), "kasa etiketi kaynak adini yazmiyor")
	_check_buyer_ship(main, sim)
	main._close_logistics()
	# Istasyon degisince isciler sifirlanir: robotlar yeni ussun besiklerinde
	# baslar (onceki ussun iscileri buraya ucmaz).
	var wk = main.view._workers
	main._set_focus(1)
	# Istasyondan ayrilip donunce sahne yeniden kurulmaz; modul degisince kurulur.
	var there: int = main._focus
	main.view._merge_job = {}
	var kept: Node3D = main.view._modules_root
	main._set_focus(0)
	_check(main.view._modules_root != kept and not kept.visible, "ayrilan istasyon ekranda kaldi")
	main._set_focus(there)
	_check(main.view._modules_root == kept and kept.visible, "donulen istasyonun sahnesi geri gelmedi")
	main._set_focus(0)
	main.sim.get_station(there)._spawn_built("truss", 40, 40)
	main._set_focus(there)
	_check(main.view._modules_root != kept, "modul degisti ama eski sahne geldi")
	main.sim.get_station(there).modules.pop_back()
	main._set_focus(there)
	var homed := true
	for a in wk._robots:
		if (a["pos"] as Vector3).distance_to(a["home"]) > 0.01 and a["job"] == "":
			homed = false
	_check(homed, "asteroite gecince robotlar besiklerinden baslamadi")
	_check_rock_pages(main, o)
	_check(wk._robots.size() <= maxi(o.robot_count(), 0), "asteroitte Safak'in robotlari var: %d > %d" % [wk._robots.size(), o.robot_count()])
	main._set_focus(0)
	_check(not main._logi.visible, "Lojistik kapanmadi")



## Alici gemi limanda gorunur: yanasirken uzakta, yuklenirken kenetli,
## satistan sonra ayrilir, sonra kaybolur (docs/11 §4.1).
func _check_buyer_ship(main: Node, sim: Sim) -> void:
	var port_id := sim._next_id
	sim._spawn_built("ship_port", 16, 12)
	sim._recalc_station()
	var cell := Vector2i(16, 12)
	var dt: int = sim.content.scenario.dock_ticks
	sim.buyer_state = Sim.BuyerState.DOCKING
	sim.buyer_port = port_id
	sim.buyer_tick = sim.tick + dt
	main._sync_slip_ships()
	_check(main.view._port_ships.has(cell), "yanasan alici gemi limanda gorunmuyor")
	var far := Vector3.ZERO
	if main.view._port_ships.has(cell):
		var ps: Dictionary = main.view._port_ships[cell]
		far = (ps["root"] as Node3D).position
		_check((ps["flames"] as Array).size() == 2, "alici geminin iki motor alevi yok: %d" % (ps["flames"] as Array).size())
		_check((ps["puffs"] as Array).size() == 8, "alici geminin sekiz iticisi yok: %d" % (ps["puffs"] as Array).size())
		# Yanasma sonunda RCS puskurur, ana motor yanmaz. Puskurmeler
		# duzensizdir: saat ilerletilir, tohum sabitlenir; hepsi birden yanmaz.
		var rcs := false
		var most := 0
		main.view._rcs_rng.seed = 7
		for k in 40:
			main.view.anim_clock += 0.1
			main.view.set_port_ship_motion(cell, BaseView.PortMotion.APPROACH, 0.8 + k * 0.004)
			var lit := 0
			for q in ps["puffs"]:
				lit += 1 if (q as Node3D).visible else 0
			rcs = rcs or lit > 0
			most = maxi(most, lit)
		_check(rcs, "yanasirken itici puskurmuyor")
		_check(most <= 2, "iticiler duzensiz degil, ayni anda %d itici yaniyor" % most)
		_check(not (ps["flames"][0] as Node3D).visible, "yanasirken ana motor yaniyor")
		# Govde kapaklari (docs/11 §2.4): yanasirken kapali, kenetlenince
		# zamanla acilir; ayrilirken once kapanir, gemi o arada bekler.
		var hinges: Array = ps["hatches"]
		_check(hinges.size() >= 4, "alici geminin govde kapaklari yok: %d" % hinges.size())
		_check(float(ps["hatch"]) == 0.0, "yanasirken kapaklar acik")
		main.view.set_port_ship_motion(cell, BaseView.PortMotion.DOCKED, 0.0)
		var first := float(ps["hatch"])
		for k in 5:
			ps["hatch_clock"] = float(ps["hatch_clock"]) - 0.5
			main.view.set_port_ship_motion(cell, BaseView.PortMotion.DOCKED, 0.0)
		_check(first < 0.5 and float(ps["hatch"]) == 1.0, "kenetlenince kapaklar zamanla acilmadi: %.2f -> %.2f" % [first, float(ps["hatch"])])
		_check(not hinges.is_empty() and absf((hinges[0]["node"] as Node3D).rotation.z) > 1.5, "acik kapak kanadi donmedi")
		main.view.set_port_ship_motion(cell, BaseView.PortMotion.DEPART, BaseView.DEPART_CLOSE * 0.5)
		_check(float(ps["hatch"]) > 0.0 and float(ps["hatch"]) < 1.0, "ayrilirken kapaklar kapanmiyor: %.2f" % float(ps["hatch"]))
		_check((ps["root"] as Node3D).position.is_equal_approx(ps["base"]), "kapaklar kapanmadan gemi ayrildi")
		main.view.set_port_ship_motion(cell, BaseView.PortMotion.DEPART, BaseView.DEPART_CLOSE)
		_check(float(ps["hatch"]) == 0.0, "ayrilma basladiginda kapaklar kapali degil")
		main.view.set_port_ship_motion(cell, BaseView.PortMotion.DEPART, 0.8)
		_check((ps["flames"][0] as Node3D).visible, "ayrilirken ana motor yanmiyor")
		main.view.set_port_ship_motion(cell, BaseView.PortMotion.APPROACH, 0.0)
	sim.buyer_state = Sim.BuyerState.LOADING
	sim.buyer_tick = sim.tick + 10
	main._sync_slip_ships()
	_check(main.view._port_ships.has(cell), "yuklenen alici gemi limanda gorunmuyor")
	if main.view._port_ships.has(cell):
		var e: Dictionary = main.view._port_ships[cell]
		var near: Vector3 = (e["root"] as Node3D).position
		_check(near.is_equal_approx(e["base"]), "yuklenen gemi kenetli degil")
		_check(not (e["flames"][0] as Node3D).visible, "kenetli gemide motor yaniyor")
		_check(far.distance_to(near) > 40.0, "yanasan gemi uzaktan gelmiyor: %.1f m" % far.distance_to(near))
	sim.buyer_state = Sim.BuyerState.NONE
	sim.buyer_port = 0
	sim.buyer_last = { "tick": sim.tick, "credits": 1, "items": {}, "port": port_id }
	main._sync_slip_ships()
	_check(main.view._port_ships.has(cell), "satistan sonra gemi hemen kayboldu")
	sim.buyer_last = { "tick": sim.tick - dt, "credits": 1, "items": {}, "port": port_id }
	main._sync_slip_ships()
	_check(not main.view._port_ships.has(cell), "ayrilan alici gemi limanda kaldi")
	sim.buyer_last = {}
	_check_player_port_ship(main, sim, port_id, cell)
	_check_ship_screen(main, sim, port_id, cell)


## Oyuncu gemisi limana yanasir (sim aninda, gorunum dock_ticks boyunca),
## kenetli durur, kalkinca doner ve motorlariyla ayrilir.
func _check_player_port_ship(main: Node, sim: Sim, port_id: int, cell: Vector2i) -> void:
	var dt: int = sim.content.scenario.dock_ticks
	main._sync_slip_ships()
	var sh := sim.spawn_ship_from_earth("tanker")
	sh.at = 0
	sh.state = Sim.ShipState.BERTHED
	sh.phase = Sim.ShipPhase.READY
	sh.berth = port_id
	main._sync_slip_ships()
	_check(main.view._port_ships.has(cell), "yanasan oyuncu gemisi limanda gorunmuyor")
	if not main.view._port_ships.has(cell):
		sim.ships.erase(sh)
		return
	var ps: Dictionary = main.view._port_ships[cell]
	var far := (ps["root"] as Node3D).position
	# Oyuncu gemisi yanasmaya bekleme yerinden baslar (uzaktan gelisi ayri).
	_check(far.distance_to(ps["base"]) > 25.0, "oyuncu gemisi bekleme yerinden yanasmiyor: %.1f m" % far.distance_to(ps["base"]))
	_check(not (ps["flames"] as Array).is_empty(), "oyuncu gemisinde motor alevi yok")
	sim.tick += dt
	main._sync_slip_ships()
	ps = main.view._port_ships[cell]
	_check((ps["root"] as Node3D).position.is_equal_approx(ps["base"]), "oyuncu gemisi yanasma suresi sonunda kenetli degil")
	sh.state = Sim.ShipState.TRANSIT
	sh.at = -1
	sh.berth = 0
	main._sync_slip_ships()
	_check(main.view._port_ships.has(cell), "kalkan oyuncu gemisi hemen kayboldu")
	sim.tick += dt * 8 / 10
	main._sync_slip_ships()
	if main.view._port_ships.has(cell):
		_check((main.view._port_ships[cell]["flames"][0] as Node3D).visible, "kalkan oyuncu gemisinin motoru yanmiyor")
	# Ayrilma ~2 km uzaklasana kadar surer; o sirada gemi istasyonla birlikte gorunur.
	sim.tick += dt * 9 / 10
	main._sync_slip_ships()
	if main.view._port_ships.has(cell):
		var pe: Dictionary = main.view._port_ships[cell]
		var away := (pe["root"] as Node3D).position.distance_to(pe["base"])
		_check(away > 1200.0 and away < 2600.0, "ayrilan gemi ~2 km uzaklasmadi: %.0f m" % away)
	else:
		_check(false, "ayrilan gemi 2 km olmadan kayboldu")
	sim.tick += dt
	main._sync_slip_ships()
	_check(not main.view._port_ships.has(cell), "ayrilan oyuncu gemisi limanda kaldi")
	sim.tick -= dt * 2 + dt * 8 / 10
	sh.at = 0
	_check_parking(main, sim, sh, port_id, cell)
	# Akis rejimi (16x ve ustu): yanasma sim suresini izlemez, gercek surede
	# oynar. Sim cok ilerlese de gemi hala yaklasir; akis saati ilerleyince kenetlenir.
	var speed: int = main._speed
	main._speed = main.TICK_RATES.find(128.0)
	sh.state = Sim.ShipState.BERTHED
	sh.berth = port_id
	main._sync_slip_ships()
	sim.tick += dt * 5
	main._sync_slip_ships()
	var pf: Dictionary = main.view._port_ships.get(cell, {})
	_check(not pf.is_empty() and not (pf["root"] as Node3D).position.is_equal_approx(pf["base"]),
		"akista yanasma sim suresiyle bitti")
	main._flow_clock += main.FLOW_DOCK_SECONDS * 1.1
	main._sync_slip_ships()
	pf = main.view._port_ships.get(cell, {})
	_check(not pf.is_empty() and (pf["root"] as Node3D).position.is_equal_approx(pf["base"]),
		"akista yanasma gercek surede bitmedi")
	# Akista uzaktan gelis: yoldaki gemi gercek surede gelir; sim onu limana
	# alinca yanasma gelisin kaldigi yerden (u < 0) devam eder.
	sh.state = Sim.ShipState.WAITING
	sh.berth = 0
	main._flow_clock += 20.0
	main._sync_slip_ships()
	sh.state = Sim.ShipState.TRANSIT
	sh.arrive_tick = sim.tick + dt
	main._sync_slip_ships()
	var hs: Dictionary = main.view._hold_ships.get(int(main._hold_slot_of.get(sh.id, -1)), {})
	_check(not hs.is_empty() and (hs["root"] as Node3D).position.distance_to(hs["hold"]) > 1500.0,
		"akista uzaktan gelis 2 km'den baslamadi")
	main._flow_clock += main.FLOW_INBOUND_SECONDS * 0.5
	sh.state = Sim.ShipState.BERTHED
	sh.berth = port_id
	main._sync_slip_ships()
	var mv: Vector2 = main._player_port_motion(port_id)
	_check(int(mv.x) == BaseView.PortMotion.APPROACH and mv.y < -0.3 and mv.y > -0.7,
		"akista yanasma gelisin kaldigi yerden devam etmedi: %.2f" % mv.y)
	# Time-lapse: akista isik gece-gunduz yanip sonmez, ortalamada durur.
	sim.tick = (sim.tick / Fixed.ORBIT_TICKS) * Fixed.ORBIT_TICKS + Fixed.ORBIT_SUNLIT_TICKS + 1
	sim._recalc_station()
	main._sync_view()
	_check(main.view.timelapse(), "akista time-lapse acilmadi")
	_check(absf(main.view._daylight_goal - float(Fixed.ORBIT_SUNLIT_TICKS) / Fixed.ORBIT_TICKS) < 0.01,
		"time-lapse'ta isik golgeye dustu: %.2f" % main.view._daylight_goal)
	main._speed = speed
	main._sync_view()
	_check(not main.view.timelapse(), "izlemede time-lapse kaldi")
	sim.tick -= dt * 5
	sim.ships.erase(sh)
	main._sync_slip_ships()


## Isi biten gemi limandan park yerine suzulur; park edenler limandan uzakta,
## yan yana durur; yeniden yanasan gemi park yerinden gelir. Yalniz goruntu.
func _check_parking(main: Node, sim: Sim, sh: Sim.Ship, port_id: int, cell: Vector2i) -> void:
	var dt: int = sim.content.scenario.dock_ticks
	var t0 := sim.tick
	sh.state = Sim.ShipState.BERTHED
	sh.berth = port_id
	main._reset_ship_watch()
	main._sync_slip_ships()
	main._sync_slip_ships()
	var from: Vector3 = main.view._port_ships[cell]["base"]
	sh.state = Sim.ShipState.WAITING
	sh.berth = 0
	main._sync_slip_ships()
	var pk: Dictionary = main.view._park_ships.get(sh.id, {})
	_check(not pk.is_empty() and not main._hold_slot_of.has(sh.id),
		"isi biten gemi park yerine gecmedi: %s" % str([main._park, main._hold_slot_of, sim.ships.map(func(x: Sim.Ship) -> Array: return [x.id, x.state, x.at])]))
	if pk.is_empty():
		return
	var root := pk["root"] as Node3D
	_check(root.position.distance_to(from) < 30.0, "park eden gemi limandan baslamadi: %.0f m" % root.position.distance_to(from))
	sim.tick += dt
	main._sync_slip_ships()
	var half := root.position
	_check(half.distance_to(pk["spot"]) > 5.0 and half.distance_to(from) > 5.0, "gemi park yerine suzulmuyor")
	sim.tick += dt + 1
	main._sync_slip_ships()
	_check(root.position.is_equal_approx(pk["spot"]), "gemi park yerine varmadi")
	_check(Vector2(root.position.x - from.x, root.position.z - from.z).length() > BaseView.PARK_GAP, "park yeri limana yakin")
	var other := sim.spawn_ship_from_earth("tanker")
	other.at = 0
	other.state = Sim.ShipState.WAITING
	main._reset_ship_watch()
	main._sync_slip_ships()
	var a: Dictionary = main.view._park_ships.get(sh.id, {})
	var b: Dictionary = main.view._park_ships.get(other.id, {})
	_check(not a.is_empty() and not b.is_empty() and (a["spot"] as Vector3).distance_to(b["spot"]) >= BaseView.PARK_SPACING - 0.1,
		"park eden gemiler yan yana degil: %s / %s" % [a.get("spot"), b.get("spot")])
	sim.ships.erase(other)
	main._sync_slip_ships()
	# Yeniden yanasma park yerinden baslar.
	var spot: Vector3 = main.view._park_ships[sh.id]["spot"]
	sh.state = Sim.ShipState.BERTHED
	sh.berth = port_id
	main._sync_slip_ships()
	var ps: Dictionary = main.view._port_ships[cell]
	var c: Vector3 = (ps["root"] as Node3D).transform * (ps["center"] as Vector3)
	_check(c.distance_to(spot) < 1.0, "yanasan gemi park yerinden gelmedi: %.0f m" % c.distance_to(spot))
	sim.tick = t0
	sh.state = Sim.ShipState.TRANSIT
	sh.berth = 0
	main._reset_ship_watch()
	main._sync_slip_ships()


## Gemi ekrani: baslik listesinden acilir, kamera gemiye kilitli; limanda
## istasyon gorunur, yolda bos uzay ve toz; parcaya dokunus bilgisini acar.
func _check_ship_screen(main: Node, sim: Sim, port_id: int, cell: Vector2i) -> void:
	var dt: int = sim.content.scenario.dock_ticks
	main._reset_ship_watch()
	var sh := sim.spawn_ship_from_earth("tanker")
	sh.at = 0
	sh.state = Sim.ShipState.BERTHED
	sh.phase = Sim.ShipPhase.READY
	sh.berth = port_id
	main._sync_view(true)
	main._title.pressed.emit()
	_check(main._pick_menu.visible, "baslik listesi acilmadi")
	var item := _button_with(main._pick_box, main._ship_label(sh))
	_check(item != null and _button_with(main._pick_box, main._station_name(0)) != null,
		"listede istasyon ya da gemi yok: %s" % str(_texts(main._pick_box)))
	if item == null:
		sim.ships.erase(sh)
		return
	item.pressed.emit()
	_check(main._ship_open == sh.id and main._ship_panel.visible and not main._view_bar.visible
		and not main._pick_menu.visible, "gemi ekrani acilmadi")
	_check(main.view.ship_mode and not main._station_body.visible and main._ship_line.visible,
		"gemi ekraninda istasyon kutusu gorunuyor")
	_check(main._title.text.begins_with(main._ship_label(sh)), "baslik gemi adini yazmiyor: " + main._title.text)
	main._sync_view()
	var ps: Dictionary = main.view._port_ships.get(cell, {})
	_check(not main.view.in_space() and not ps.is_empty() and main.view._follow.get("root") == ps.get("root"),
		"limandaki gemiye kilitlenmedi")
	main.view._ship_process(0.016)
	if not ps.is_empty():
		var c: Vector3 = (ps["root"] as Node3D).global_transform * (main.view._design_center(ps["design"]) + ps["o"])
		_check(main.view.target.is_equal_approx(c), "kamera hedefi gemi ortasi degil")
	# Parca: dokunulan yer o parcayi bulur, panel parcayi anlatir.
	var parts: Array = main._sd_view_parts(sim.ship_def(sh).design)
	var tank := -1
	for i in parts.size():
		if String(parts[i]["p"]) == "tank_liquid":
			tank = i
	var at: Variant = main.view.part_screen_pos(tank)
	_check(at != null and main.view._pick_part(at) == tank, "ekrandaki tanka dokunus tanki bulmadi")
	main._on_ship_part_tapped(tank)
	main._refresh_ship_panel()
	_check(main._ship_panel_title.text == main.content.get_ship_part("tank_liquid").name
		and main._ship_panel_text.text.contains("depo: su (0/4000)") and main._ship_whole.visible,
		"tank paneli: %s / %s" % [main._ship_panel_title.text, main._ship_panel_text.text])
	main._sync_view()
	main.view._ship_process(0.016)
	_check(main.view._highlight.visible, "secili parca vurgulanmadi")
	main._on_ship_part_tapped(tank)
	_check(main._ship_part == -1, "ayni parcaya ikinci dokunus secimi kaldirmadi")
	main._refresh_ship_panel()
	_check(main._ship_panel_text.text.contains("tahsis: yok") and not main._ship_panel_text.text.contains("yakıt deposu"),
		"genel bakis yok ya da ustteki kutuyu tekrarliyor: " + main._ship_panel_text.text)
	# Ust kutu: yakit satiri ve cubugu.
	_check(main._ship_info.visible and main._ship_info.get_child_count() >= 1, "gemi bilgi kutusu bos")
	if main._ship_info.get_child_count() >= 1:
		var row0: Node = main._ship_info.get_child(0)
		_check((row0.get_child(0) as Label).text.begins_with("yakıt") and (row0.get_child(1) as ProgressBar).visible,
			"bilgi kutusunda yakit cubugu yok")
	# Kalkis: ayrilma limanda oynar, sonra bos uzay ve kayan toz.
	sh.state = Sim.ShipState.TRANSIT
	sh.berth = 0
	sh.arrive_tick = sim.tick + 500
	main._sync_view()
	_check(not main.view.in_space(), "ayrilan gemi hemen bos uzaya gecti (manevra gorunmedi)")
	sim.tick += dt + 1
	main._sync_view()
	_check(not main.view.in_space() and main.view._modules_root.visible, "uzaklasan gemide istasyon cizilmiyor")
	sim.tick += dt
	main._sync_view()
	main.view._ship_process(0.016)
	# Yolda geri donus: gemi doner, sonra motor yanar, toz durup ters akar.
	sh.turn_tick = sim.tick
	main._sync_view()
	_check(main.view.turning(), "geri donen gemide donus manevrasi baslamadi")
	main.view.set_ship_time_scale(1.0)
	for _i in 120:
		main.view._ship_process(0.1)
	_check(absf(absf(main.view._space_ship.basis.get_euler().y) - PI) < 0.05, "gemi 180 derece donmedi")
	_check(main.view._dust_v < 0.0, "donus sonrasi toz ters akmiyor")
	main._sync_view()
	_check(not main.view.turning(), "donus manevrasi ikinci kez oynadi")
	sh.turn_tick = -1
	# Ayni tasarimli baska gemiye gecis: kapaklar oynamaz, aninda o geminin hali.
	var dz: Array = main._sd_view_parts(sim.ship_def(sh).design)
	main.view.ship_focus({ "kind": "space", "design": dz, "hatch": 1.0, "ship": 501 })
	main.view.ship_focus({ "kind": "space", "design": dz, "hatch": 0.0, "ship": 502 })
	_check(main.view._space_hatch == 0.0, "gemi degisince kapak animasyonla kapandi")
	# Hedefteki gemi: asteroit cizilir; yoldayken gizli.
	main.view.ship_focus({ "kind": "space", "design": dz, "hatch": 1.0, "ship": 502,
		"rock": { "id": "nea_x", "kind": "M", "diameter": 400 } })
	_check(main.view._space_rock != null and main.view._space_rock.visible, "hedefte asteroit cizilmiyor")
	# Inis araci isi: arac besikten ayrilir; is bitince yerine doner.
	dz = main._sd_view_parts(main.content.get_variant("research_ship", "mk1").design)
	main.view.ship_focus({ "kind": "space", "design": dz, "hatch": 1.0, "ship": 502,
		"rock": { "id": "nea_x", "kind": "M", "diameter": 400 }, "work": "lander" })
	var an: Dictionary = main.view._space_ship.get_meta("anim", {})
	_check(not (an.get("landers", []) as Array).is_empty(), "inis araci dugumu yok")
	_check(not (an.get("dish", []) as Array).is_empty(), "radar canagi dugumu yok")
	if not (an.get("landers", []) as Array).is_empty():
		var ld := an["landers"][0] as Node3D
		main.view._work_since = 0.0
		main.view._traffic.sim_now = main.view.LANDER_FLY + 30.0
		main.view._update_work()
		_check(ld.position.distance_to(ld.get_meta("home")) > 50.0, "inis araci yuzeye inmedi")
		main.view.ship_focus({ "kind": "space", "design": dz, "hatch": 1.0, "ship": 502,
			"rock": { "id": "nea_x", "kind": "M", "diameter": 400 }, "work": "deck" })
		main.view._work_t = 3.0
		main.view._update_work()
		_check(ld.position == ld.get_meta("home"), "is degisince inis araci yerine donmedi")
		_check((an["dish"][0] as Node3D).rotation != Vector3.ZERO, "canak taramiyor")
	main.view.ship_focus({ "kind": "space", "design": dz, "moving": true, "ship": 502 })
	_check(not main.view._space_rock.visible, "yolda asteroit gorunuyor")
	_check(main.view.in_space() and main.view._dust.visible and not main.view._modules_root.visible,
		"yoldaki gemi bos uzayda tozla gorunmuyor")
	main._refresh_ship_panel()
	_check(main._ship_line.text.contains("yolda"), "ust kutu gemi durumunu yazmiyor: " + main._ship_line.text)
	# Varis: yanasma bastan oynar, istasyon gorunur.
	sh.state = Sim.ShipState.BERTHED
	sh.berth = port_id
	main._sync_view()
	ps = main.view._port_ships.get(cell, {})
	_check(not main.view.in_space() and main.view._modules_root.visible, "yanasan gemide istasyon gorunmuyor")
	_check(not ps.is_empty() and (ps["root"] as Node3D).position.distance_to(ps["base"]) > 25.0,
		"yoldan gelen gemi yanasmayi oynamadi")
	main._close_ship()
	_check(not main.view.ship_mode and main._view_bar.visible and main._station_body.visible
		and main._title.text.begins_with(main._station_name(0)), "gemi ekrani kapanmadi")
	sim.tick -= dt + 1
	sim.ships.erase(sh)
	main._reset_ship_watch()
	main._sync_view(true)


var _drag_box: ScrollContainer
var _drag_button: Button
var _drag_presses := 0


## Surukleyerek kaydirma (game/drag_scroll.gd): dugmenin ustunden baslayan
## surukleme listeyi kaydirir, dugmeye basilmis sayilmaz; dokunus dugmeye basar.
func _drag_setup() -> void:
	_drag_box = ScrollContainer.new()
	_drag_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_drag_box.position = Vector2(20, 20)
	_drag_box.size = Vector2(300, 300)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drag_box.add_child(vb)
	for i in 30:
		var b := Button.new()
		b.text = "satir %d" % i
		b.custom_minimum_size = Vector2(0, 60)
		vb.add_child(b)
		if i == 1:
			_drag_button = b
			b.pressed.connect(func() -> void: _drag_presses += 1)
	main._ui.add_child(_drag_box)


func _drag_check() -> void:
	main._close_ship()
	main._close_map()
	var p := _drag_button.get_global_rect().get_center()
	_send_press(p, true)
	for k in 10:
		_send_motion(p - Vector2(0, 20 * (k + 1)))
	_send_press(p - Vector2(0, 200), false)
	_check(_drag_box.scroll_vertical >= 150, "surukleme listeyi kaydirmadi: %d" % _drag_box.scroll_vertical)
	_check(_drag_presses == 0, "surukleme dugmeye basmis sayildi")
	_drag_box.scroll_vertical = 0
	p = _drag_button.get_global_rect().get_center()
	_send_press(p, true)
	_send_press(p, false)
	_check(_drag_presses == 1, "dokunus dugmeye basmadi")
	_drag_box.queue_free()


func _send_press(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _send_motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


## Etiket ve dugme yazilari (Lojistik denetimi).
func _all_texts(n: Node) -> Array[String]:
	var out: Array[String] = []
	for c in n.find_children("*", "", true, false):
		if c is Label:
			out.append((c as Label).text)
		elif c is Button:
			out.append((c as Button).text)
	return out


func _dump_hits(n: Node, p: Vector2, depth: int) -> void:
	for c in n.get_children():
		var ctl := c as Control
		if ctl == null or not ctl.visible:
			continue
		if ctl.get_global_rect().has_point(p):
			print("  ".repeat(depth), ctl.get_class(), " ", ctl.name, " filter=", ctl.mouse_filter, " ", ctl.get_global_rect())
			_dump_hits(ctl, p, depth + 1)


## Ana istasyona modulu ilk uygun hucreye koyar ve kurulmus sayar.
func _place_built_main(def_id: String) -> Sim.StationModule:
	var sim: Sim = main.sim
	for r in range(1, 8):
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if sim.place_error(x, y, def_id) == Sim.PlaceError.OK:
					sim.apply_action({ "type": "place", "x": x, "y": y, "module": def_id })
					sim.apply_action({ "type": "commit" })
					var m := sim.module_at(x, y)
					m.state = Sim.ModuleState.IDLE
					sim._mark_built(m.def_id)
					return m
	return null


## Hizli oyunda uyari cikinca hiz duser; ayni uyari hemen yeniden yavaslatmaz.
## "Siradaki olay" biten insaatta durur.
func _check_alarm(sim: Sim) -> void:
	var keep: int = sim.credits
	main._alarms = {}
	main._watch_events()
	for key in main._alarm_now().keys():
		main._alarms[key] = sim.tick
	main._on_speed_selected(main.TICK_RATES.size() - 1)
	_check(not main._watch_events() and main._speed == main.TICK_RATES.size() - 1, "uyari yokken yavasladi")
	sim.credits = -100
	main._alarms.erase("borc")
	_check(main._watch_events() and main._speed == main.CALM_SPEED, "kasa eksiye dusunce yavaslamadi")
	_check(main._toast.text.contains("Oyun yavaşladı"), "yavaslama nedeni yazilmadi")
	main._on_speed_selected(main.TICK_RATES.size() - 1)
	_check(not main._watch_events(), "ayni uyari yeniden yavaslatti")
	sim.credits = keep
	main._skip_to_event()
	_check(main._skip_until > sim.tick and main._speed == main.CALM_SPEED, "siradaki olay baslamadi")
	var m: Sim.StationModule = sim.modules.back()
	var state := m.state
	main._news_since()
	m.state = Sim.ModuleState.IDLE
	main._news_mark["built"].erase(m.id)
	_check(main._watch_events() and main._skip_until == 0, "biten insaat ileri sarmayi durdurmadi")
	_check(main._toast.text.begins_with("Kuruldu"), "olayin adi yazilmadi")
	m.state = state
	main._on_speed_selected(0)
	main._run_sim(500)


## Depo sayfasindaki "+": son kurulan boy acilir, satir isaretlenir, onaydan
## sonra ayni sayfaya donulur. Cagiran buyuk ambarin arastirmasini acti.
## Bilgi sayfalarindaki "+" yalniz tasarim menusunde olan modulde gorunur.
## Dokumhane: on kosulu (Metal Rafinerisi) hic kurulmadi ve o da kilitli ->
## menude yok, Imalat'ta ne satiri ne "+"si var. Tek adim kalinca (Metal
## Rafinerisi acik, kendi arastirmasi tamam) menude soluk gorunur; satir ve "+" gelir.
## Gece/gunduz gecisi malzemenin SHADER'ini degistirmez: parlama ozelligi hep
## acik, yalniz gucu degisir. Ozelligi acip kapamak web'de her gece basinda (ve
## akis hizina her geciste) 6 program derletiyordu: telefonda ~0,9 sn donma.
## Art arda yerlestirmede taslak bastan kurulmaz, yalniz eklenen eylem
## uygulanir (main._extend_draft). Sonuc bastan kurulan taslakla ayni olmali;
## gercek kosu degisince (eylem) hizli yol kullanilmamali; geri al calismali.
func _check_draft_extend() -> void:
	var rev0: int = main._draft_rev
	var draft0: Sim = main._draft
	for mid: String in ["warehouse", "habitat", "warehouse_2", "solar", "tank_water", "radiator"]:
		if main._dst().quick_block(mid) == Sim.PlaceError.OK:
			main._auto_place(mid)
	_check(main._ops.size() >= 5, "art arda yerlestirme taslaga girmedi: %d" % main._ops.size())
	_check(main._draft == draft0, "art arda yerlestirmede taslak bastan kuruldu (hizli yol calismiyor)")
	_check(main._draft_rev > rev0, "taslak degisti ama gorunum anahtari ayni kaldi")
	var fresh: Sim = main.sim.clone()
	for op in main._ops:
		_check(fresh.apply_action(op), "taslak eylemi taze kopyada uygulanamadi")
	_check(str(fresh.to_dict()) == str(main._draft.to_dict()), "eklenerek buyuyen taslak, bastan kurulandan farkli")
	# Yerlesim gorunumu de yetisiyor: anahtar degisti, sahne taslaktaki modulleri gosteriyor.
	var key0: String = main._view_key()
	main._auto_place("battery")
	_check(main._view_key() != key0, "yerlestirmeden sonra gorunum anahtari degismedi")
	# Gercek kosu degisince (burada: zararsiz bir eylem) hizli yol kapanir.
	var n_ops: int = main._ops.size()
	main._do({ "type": "set_vent", "vent": false })
	var draft1: Sim = main._draft
	main._auto_place("battery")
	_check(main._ops.size() > n_ops, "gercek eylemden sonra yerlestirme taslaga girmedi")
	_check(main._draft != draft1, "gercek kosu degistigi halde taslak bastan kurulmadi")
	# Geri al: son eklenen gider, taslak yine bastan kurulanla ayni.
	var mods: int = main._dst().modules.size()
	main._design_undo()
	_check(main._dst().modules.size() < mods, "geri al taslaktan modul cikarmadi")
	fresh = main.sim.clone()
	for op in main._ops:
		fresh.apply_action(op)
	_check(str(fresh.to_dict()) == str(main._draft.to_dict()), "geri aldiktan sonra taslak bastan kurulandan farkli")


## "Sadece en büyük modüller" (Akin, 2026-12-29; varsayilan acik): boy sekmeleri
## yok, her turun acik en buyuk boyu listelenir ve boyu yaninda yazar; daha
## kucugu listelenmez; ustundeki tek arastirmalik boy bilim isaretiyle kalir.
## Cagrildiginda: Buyuk ambar acik (rob_truss), Dev ambar tek arastirma uzakta
## (rob_swarm; on kosullari tamam).
func _check_big_only(gid: String) -> void:
	var here: Sim = main.st()
	var only := main._group_big_checks[gid] as CheckBox
	var tabs := (main._group_tier_tabs[gid][2] as Control).get_parent() as Control
	_check(here.module_unlocked("warehouse_2") and here.research_unlock("warehouse_3") == "rob_swarm",
		"deneme: buyuk ambar acik, dev ambar tek arastirma uzakta olmali")
	_check(only.visible and only.button_pressed and only.text == "Sadece en büyük modüller", "'en buyukler' kutusu gorunmuyor ya da isaretsiz")
	_check(not tabs.visible, "'en buyukler' kipinde boy sekmeleri gorunuyor")
	_check((main._palette_buttons["warehouse_2"] as Control).visible, "kurulabilen en buyuk ambar listede yok")
	_check(not (main._palette_buttons["warehouse"] as Control).visible, "buyugu listelenen kucuk ambar listede")
	_check((main._palette_buttons["warehouse_3"] as Control).visible and (main._menu_flasks["warehouse_3"] as Control).visible,
		"tek arastirmalik dev ambar bilim isaretiyle listede degil")
	_check(not (main._palette_buttons["warehouse_4"] as Control).visible, "iki arastirma uzaktaki devasa ambar listede")
	var base_name: String = main.content.get_module("warehouse").short_name
	for pair: Array in [["warehouse_2", "Büyük"], ["warehouse_3", "Dev"]]:
		var tag := main._menu_sizes[pair[0]] as Label
		_check(tag.visible and tag.text == String(pair[1]), "%s satirinda boy yazmiyor: %s" % [pair[0], tag.text])
		_check((main._menu_names[pair[0]] as Label).text == base_name, "%s satirinda ad yalin degil: %s" % [pair[0], (main._menu_names[pair[0]] as Label).text])
	# Kural butun gruplarda: menude olan (ok) ve ailesinin acik en buyuk
	# boyundan kucuk olmayan her modul listede, otekiler degil.
	var top := {}
	for mid: String in main._palette_buttons.keys():
		if mid != "remove" and main._menu_ok(mid, here) and here.module_unlocked(mid):
			var d: ContentDb.ModuleDef = main.content.get_module(mid)
			top[d.base_id()] = maxi(int(top.get(d.base_id(), 0)), d.tier)
	var small_tagged := 0
	for mid: String in main._palette_buttons.keys():
		if mid == "remove":
			continue
		var d: ContentDb.ModuleDef = main.content.get_module(mid)
		var want: bool = main._menu_ok(mid, here) and d.tier >= int(top.get(d.base_id(), 0))
		_check((main._palette_buttons[mid] as Control).visible == want, "'en buyukler' listesi kurala uymuyor: %s" % mid)
		if want and main._group_of(mid) == gid and d.tier == 1 and main._menu_sizes.has(mid):
			small_tagged += 1
			_check((main._menu_sizes[mid] as Label).visible and (main._menu_sizes[mid] as Label).text == "Küçük",
				"buyugu acilmamis turde 'Küçük' yazmiyor: %s" % mid)
	_check(small_tagged > 0, "deneme: grupta kucuk boyda kalan tur yok")
	# Dev ambara dokunmak arastirmayi sorar (secilmez); buyuk ambar secilir.
	main._pick_module("warehouse_3")
	_check(main._tool != "warehouse_3", "arastirmalik dev ambar secilebildi")
	main._close_confirm()
	main._close_help()
	# Listeden cikan kucuk boy seciliyse secim listelenen boya gecer.
	main._set_tool("warehouse")
	main._filter_palette()
	_check(main._tool == "warehouse_2" and String(main._group_choice[gid]) == "warehouse_2",
		"secili kucuk ambar listelenen boya gecmedi: %s" % main._tool)
	var sub := (main._group_buttons[gid] as Button).get_meta("sub") as Label
	_check(sub.text == base_name, "grup dugmesinde boy onekisiz ad yazmiyor: %s" % sub.text)
	# "+" (bilgi sayfasi) ailenin listelenen satirini isaretler.
	main._close_group_menu()
	main._mark_base = "warehouse"
	main._open_group_menu(gid)
	_check(main._mark_frame.get_parent() == main._palette_buttons["warehouse_2"], "'+' isareti listelenen boyda degil")
	main._close_group_menu()
	# Kutu: kapaninca sekmeler secili modulun boyunda gelir, adlar eskisi gibi;
	# butun gruplarin kutusu ayni ayari gosterir. Deneme oyuncunun ayar
	# dosyasina yazmaz (persist kapali).
	var cfg_was := FileAccess.file_exists(main.SETTINGS_PATH)
	var cfg_time := FileAccess.get_modified_time(main.SETTINGS_PATH) if cfg_was else 0
	only.button_pressed = false
	_check(FileAccess.file_exists(main.SETTINGS_PATH) == cfg_was
		and (not cfg_was or FileAccess.get_modified_time(main.SETTINGS_PATH) == cfg_time), "deneme ayar dosyasina yazdi")
	_check(not main.big_only and tabs.visible and int(main._group_tier[gid]) == 2, "kutu kapaninca sekmeler secili boyda gelmedi")
	_check((main._palette_buttons["warehouse_2"] as Control).visible and not (main._palette_buttons["warehouse_3"] as Control).visible
		and not (main._palette_buttons["warehouse"] as Control).visible, "kutu kapaliyken buyuk sekmesi yanlis")
	_check(not (main._menu_sizes["warehouse_2"] as Control).visible
		and (main._menu_names["warehouse_2"] as Label).text == main.content.get_module("warehouse_2").short_name,
		"kutu kapaliyken boy etiketi kaldi ya da ad degisti")
	_check(sub.text == main.content.get_module("warehouse_2").short_name, "kutu kapaliyken grup dugmesinin adi: %s" % sub.text)
	for g: String in main._group_big_checks.keys():
		_check(not (main._group_big_checks[g] as CheckBox).button_pressed, "kutu oteki grupta isaretli kaldi: %s" % g)
	only.button_pressed = true
	_check(main.big_only and not tabs.visible and (main._palette_buttons["warehouse_3"] as Control).visible
		and not (main._palette_buttons["warehouse"] as Control).visible, "kutu yeniden isaretlenince liste donmedi")
	for g: String in main._group_big_checks.keys():
		_check((main._group_big_checks[g] as CheckBox).button_pressed, "kutu oteki grupta isaretlenmedi: %s" % g)


## Dolgu parca (tests/test_filler.gd kurallari) tasarim ekraninda: ussu tutan
## modul sokulunce yerinde omurga kalir (sayilara ve faturaya girmez), kalan
## omurgaya dokunmak sokuleni geri getirir, omurganin ustune modul kurulur,
## ussu tutan omurga sokulemez; kabul edilince gercek us taslakla ayni olur.
## Yeniden duzenle (2026-12-29): dugme yalniz taslak bosken gorunur; plan
## karelere bolunur; duzenlenmis taslaga ekleme / cikarma yok; kayanlar sari;
## kabulde gercek us taslakla ayni yere gecer.
func _check_rearrange() -> void:
	var sim: Sim = main.st()
	# Daginik us: iki uzun omurga kolu, uclarinda moduller.
	for i in range(1, 11):
		sim._spawn_built("truss", i, 0)
		sim._spawn_built("truss", -i, 0)
	sim._spawn_built("warehouse", 11, 0)
	sim._spawn_built("warehouse", 11, 1)
	sim._spawn_built("solar", -11, 0)
	sim._spawn_built("solar", -11, 1)
	sim._spawn_built("tank_water", 10, 1)
	sim._recalc_station()
	main._layout_key = ""
	var before := sim.modules.size()
	main._enter_design()
	main._refresh()
	_check(main._rearrange_button.visible, "yeniden duzenle dugmesi bos taslakta gorunmuyor")
	_check(main._palette.visible and not main._rearrange_row.visible and not main._rearrange_note.visible,
		"tasarim cubugu baslangicta olagan halinde degil")
	# Taslakta degisiklik varken dugme yok.
	main._set_tool("warehouse")
	main._auto_check.button_pressed = false
	main._on_cell_tapped(Vector2i(11, -1))
	_check(main._ops.size() == 1, "deneme: ambar taslaga eklenemedi")
	main._refresh()
	_check(not main._rearrange_button.visible, "taslakta degisiklik varken yeniden duzenle dugmesi gorunuyor")
	main._start_rearrange()
	_check(main._rearrange_job == null, "taslakta degisiklik varken yeniden duzenleme basladi")
	main._design_undo()
	main._refresh()
	_check(main._rearrange_button.visible, "geri alinca yeniden duzenle dugmesi donmedi")
	# Plan baslar, durdurulur: taslak degismez.
	main._start_rearrange()
	_check(main._rearrange_job != null, "yeniden duzenleme baslamadi")
	_check(main._working(), "plan surerken oyun bosta sayiliyor (kare tavani 10'a iner)")
	_check(main._rearrange_row.visible and not main._palette.visible and not main._rearrange_button.visible,
		"plan cikarilirken ilerleme satiri yok ya da palet acik")
	_check(main._accept_button.disabled, "plan cikarilirken kabul dugmesi acik")
	main._on_cell_tapped(Vector2i(11, -1))
	_check(main._ops.is_empty(), "plan cikarilirken dokunus taslagi degistirdi")
	main._stop_rearrange()
	_check(main._rearrange_job == null and main._ops.is_empty(), "durdurulan plan taslakta iz birakti")
	_check(main._palette.visible and main._rearrange_button.visible and not main._accept_button.disabled,
		"durdurulunca tasarim cubugu olagan haline donmedi")
	# Plan sonuna kadar.
	main._start_rearrange()
	var guard := 0
	while main._rearrange_job != null and guard < 2000:
		main._rearrange_tick()
		guard += 1
	_check(main._rearrange_job == null, "yeniden duzenleme bitmedi")
	_check(main._rearranged(), "plan taslaga girmedi: %s" % main._toast.text)
	_check(main._ops.size() == 1, "duzenleme taslakta tek eylem degil: %d" % main._ops.size())
	_check(main._toast.text.begins_with("⇄ Yeniden düzenlendi"), "duzenleme bildirilmedi: %s" % main._toast.text)
	main._refresh()
	_check(not main._palette.visible and not main._rearrange_button.visible and not main._auto_check.visible,
		"duzenlenmis taslakta palet / dugme gorunuyor")
	_check(main._rearrange_note.visible and main._rearrange_note.text.contains("kabul et"),
		"duzenlenmis taslakta not yok")
	_check(main._design_tag.text.contains("⇄"), "sayacta kayan modul yok: %s" % main._design_tag.text)
	var diff: Array = main._draft_diff()
	var moved: int = (diff[3] as Array).size()
	_check(moved >= 5, "kayan modul az: %d" % moved)
	_check((diff[1] as Array).size() >= 10, "gereksiz omurgalar sokulmuyor: %d" % (diff[1] as Array).size())
	_check(main._design_added_bill().is_empty(), "eldeki omurgalar yeterken fatura cikti")
	# Kayanlar sari (MOVE), yeni yerlerinde; sokulecekler kirmizi.
	var yellow := 0
	var red := 0
	for e: Dictionary in main._layout_entries():
		if int(e["look"]) == BaseView.Look.MOVE:
			yellow += 1
			var dm: Sim.StationModule = main._dst().get_module(int(e["id"]))
			_check(dm != null and dm.x == int(e["x"]) and dm.y == int(e["y"]), "sari modul taslaktaki yerinde degil")
		elif int(e["look"]) == BaseView.Look.REMOVE:
			red += 1
	_check(yellow == moved, "sari girdi sayisi kayan modul sayisi degil: %d / %d" % [yellow, moved])
	_check(red == (diff[1] as Array).size(), "kirmizi girdi sayisi sokulen sayisi degil")
	main._sync_view(true)
	# Ekleme / cikarma yok.
	_check(main._valid_cells().is_empty(), "duzenlenmis taslakta konabilir hucre boyaniyor")
	var free: Vector2i = main._dst().placeable_cells("warehouse")[0]
	main._on_cell_tapped(free)
	_check(main._ops.size() == 1, "duzenlenmis taslaga modul eklenebildi")
	_check(main._toast.text.begins_with("Yeniden düzenlenmiş taslak"), "ekleme reddi bildirilmedi: %s" % main._toast.text)
	main._set_tool("remove")
	var any: Sim.StationModule = (diff[3] as Array)[0]
	main._on_cell_tapped(Vector2i(any.x, any.y))
	_check(main._ops.size() == 1, "duzenlenmis taslaktan modul sokulebildi")
	_check(not main._push_change([main._ops[0], main._at({ "type": "place", "x": free.x, "y": free.y, "module": "warehouse" })]),
		"duzenlenmis taslaga eylem eklenebildi")
	# Geri al = vazgec; ileri al = yine duzenli.
	main._design_undo()
	main._refresh()
	_check(main._ops.is_empty() and not main._rearranged() and main._palette.visible and main._rearrange_button.visible,
		"geri al duzenlemeyi geri almadi")
	main._design_redo()
	main._refresh()
	_check(main._rearranged() and not main._palette.visible, "ileri al duzenlemeyi geri getirmedi")
	# Kabul: gercek us taslaktaki yerlesime gecer.
	var want := {}
	for m: Sim.StationModule in main._dst().modules:
		want[m.id] = [m.def_id, m.x, m.y, m.foot_dir]
	main._accept_design_go()
	_check(not main.design, "kabulden sonra tasarim modu acik")
	_check(main._toast.text.contains("yeniden düzenlendi"), "kabul bildirilmedi: %s" % main._toast.text)
	var real: Sim = main.st()
	var got := {}
	for m: Sim.StationModule in real.modules:
		got[m.id] = [m.def_id, m.x, m.y, m.foot_dir]
	_check(got == want, "kabulden sonra gercek us taslakla ayni degil")
	_check(real.modules.size() < before, "gereksiz omurgalar gercek uste sokulmedi")
	_check(real._stays_connected_without(null, false), "duzenlenen us bolunmus")
	_check(real.planned_count() == 0, "kabulden sonra tasari kaldi")
	_check_rebuild()
	# Duzenli us: ikinci kez bir sey degismez, taslak bos kalir.
	main._enter_design()
	main._start_rearrange()
	guard = 0
	while main._rearrange_job != null and guard < 2000:
		main._rearrange_tick()
		guard += 1
	_check(main._ops.is_empty() and not main._rearranged(), "duzenli us ikinci kez duzenlendi")
	_check(main._toast.text.begins_with("Üs zaten derli toplu"), "degisiklik olmadigi bildirilmedi: %s" % main._toast.text)
	main._cancel_design()
	_check(not main.design, "bos taslakla tasarimdan cikilamadi")
	print("  yeniden duzenleme: %d modul kaydi, %d omurga sokuldu" % [moved, before - real.modules.size()])


## "Yeniden düzenle" + "Küçük modülleri sök" (Akin, 2026-12-29): sokulebilecek
## kucuk modul varsa dugme once secenek satirini acar (kutu isaretli gelir;
## Basla / Vazgec). Kutu isaretliyken plan kucukleri hic yerlestirmez; kabulde
## sokulurler. Kucuk yoksa plan sorulmadan baslar.
## Ekranda dort basamaktan uzun sayi yok (Akin, 2026-12-29; kural ve ayrinti
## tests/test_numfmt.gd): para ve adet "k / M / Mr", kutle, guc ve enerji
## birimin buyuguyle. Tam sayi yalniz satin alma onaylarinda.
func _check_numbers() -> void:
	_check(main._short(9999) == "9999" and main._short(12345) == "12,3k" and main._short(29454711372) == "29,4Mr",
		"kisa sayi yanlis: %s %s %s" % [main._short(9999), main._short(12345), main._short(29454711372)])
	_check(main._money_short(84000) == "84k ₢" and main._money_short(-1234567) == "-1,23M ₢", "kisa para yanlis: " + main._money_short(84000))
	_check(main._exact(29454711372) == "29.454.711.372", "tam sayi yanlis: " + main._exact(29454711372))
	_check(main._fmt(462096, "struct") == "462k" and main._fmt(7, "elec") == "7", "adet yanlis: " + main._fmt(462096, "struct"))
	_check(main._fmt(1217842985, "regolith") == "1,21 kt" and main._fmt(780302072, "water") == "780 t"
		and main._fmt(9000, "water") == "9 kg" and main._fmt(20, "pgm") == "0,02 kg" and main._fmt_short(120000, "o2") == "120 kg",
		"kutle yanlis: %s %s %s" % [main._fmt(1217842985, "regolith"), main._fmt(9000, "water"), main._fmt(20, "pgm")])
	_check(main._kg(12345678) == "12,3 t" and main._tons(12500000000) == "12,5 kt" and main._tons(3200000) == "3,2 t",
		"kutle yanlis: %s %s" % [main._kg(12345678), main._tons(12500000000)])
	# Guc: Wh / tick x 60 / 1000 = kW.
	_check(main._kw(100) == "6 kW" and main._kw(1371183) == "82,2 MW" and main._kw_of(8) == "8 kW",
		"guc yanlis: %s %s" % [main._kw(100), main._kw(1371183)])
	_check(main._kw_pair(1371183, 1554000) == "82,2 / 93,2 MW" and main._kw_pair(100, 200) == "6 / 12 kW",
		"guc cifti yanlis: " + main._kw_pair(1371183, 1554000))
	_check(main._kwh(50000) == "50 kWh" and main._kwh(125000000) == "125 MWh" and main._wh(500) == "500 Wh" and main._wh(50000) == "50 kWh",
		"enerji yanlis: %s %s" % [main._kwh(125000000), main._wh(500)])
	# Ust cubuk ve depo satiri buyuk degerle de dort basamagi asmaz.
	var credits0: int = main.sim.credits
	var struct0: int = main.sim.amount_of("struct")
	var cap0: Dictionary = main.sim.store_capacity.duplicate()
	main.sim.credits = 29454711372
	main.sim.store_capacity["struct"] = 600080
	main.sim.store["struct"] = 600068
	main._refresh()
	_check(main._credits.text.contains("29,4Mr ₢") and not main._credits.text.contains("29.454"),
		"ust cubukta kredi kisa degil: " + main._credits.text)
	_check(main._bill.text.contains("600k/"), "ust cubukta yapi tasi kisa degil: " + main._bill.text)
	_check(main._blocks_short({ "struct": 12345, "mech": 7 }).contains("12,3k") and main._blocks_short({ "struct": 12345, "mech": 7 }).contains("7"),
		"yapi tasi listesi kisa degil: " + main._blocks_short({ "struct": 12345, "mech": 7 }))
	main.sim.credits = credits0
	main.sim.store["struct"] = struct0
	main.sim.store_capacity = cap0
	main._refresh()


func _check_rearrange_small() -> void:
	var sim: Sim = main.st()
	for i in range(1, 9):
		sim._spawn_built("truss", i, 0)
	for i in range(1, 5):
		sim._spawn_built("warehouse", i, 1)
	sim._spawn_built("solar", 5, 1)
	sim._spawn_built("solar", 6, 1)
	sim._spawn_built("tank_water", 7, 1)
	sim.research["rob_truss"] = 1
	sim.research["enj_thinfilm"] = 1
	sim._effects_valid = false
	for mid: String in ["warehouse_2", "solar_2"]:
		_check(sim.apply_action({ "type": "quick_build", "module": mid }), "deneme: %s konamadi" % mid)
	for m in sim.modules:
		if not m.is_built():
			m.state = Sim.ModuleState.IDLE
			m.staged = {}
			sim._mark_built(m.def_id)
	sim._recalc_station()
	main._layout_key = ""
	_check(sim.droppable_small().size() == 6, "deneme: 6 kucuk modul bekleniyordu: %d" % sim.droppable_small().size())
	var before := sim.modules.size()
	main._enter_design()
	main._refresh()
	# Bos taslakta dugme gorunur, "Fatura —" yazisi yer tutmaz.
	_check(main._rearrange_button.visible and not main._design_bill.visible, "bos taslakta fatura yazisi dugmenin yaninda")
	# Dugme secenek satirini acar; plan baslamaz.
	main._rearrange_button.pressed.emit()
	main._refresh()
	_check(main._rearrange_asking and main._rearrange_job == null, "dugme secenek satirini acmadi")
	_check(main._rearrange_opts.visible and not main._palette.visible and not main._rearrange_button.visible
		and not main._rearrange_row.visible and not main._auto_check.visible, "secenek satirinda cubuk yanlis")
	_check(main._rearrange_drop.button_pressed and main._rearrange_drop.text == "Küçük modülleri sök (6)",
		"kutu isaretli ve sayili gelmedi: %s" % main._rearrange_drop.text)
	_check(main._accept_button.disabled and main._undo_button.disabled and main._redo_button.disabled, "secenek acikken kabul / geri al acik")
	# Secenek acikken sahneye dokunmak modul koymaz; kabul de calismaz.
	main._set_tool("warehouse")
	main._auto_check.button_pressed = false
	main._on_cell_tapped(Vector2i(9, 0))
	_check(main._ops.is_empty(), "secenek acikken sahneye dokunmak modul koydu")
	main._accept_design()
	_check(main.design, "secenek acikken kabul tasarimdan cikardi")
	# Vazgec: olagan cubuk doner.
	main._dismiss_rearrange()
	main._refresh()
	_check(not main._rearrange_asking and main._palette.visible and main._rearrange_button.visible
		and not main._rearrange_opts.visible and not main._accept_button.disabled, "vazgec olagan cubugu getirmedi")
	main._on_cell_tapped(Vector2i(9, 0))
	_check(main._ops.size() == 1, "deneme: vazgecten sonra modul konamadi")
	main._refresh()
	_check(main._design_bill.visible and not main._rearrange_button.visible, "dolu taslakta fatura yazisi yok")
	main._design_undo()
	main._refresh()
	# ✗ secenegi de kapatir (taslak bos: tasarimdan cikar).
	main._ask_rearrange()
	_check(main._rearrange_asking, "deneme: secenek ikinci kez acilmadi")
	main._cancel_design()
	_check(not main.design and not main._rearrange_asking, "✗ secenek satirini kapatmadi")
	main._enter_design()
	main._refresh()
	_check(not main._rearrange_asking and main._palette.visible, "tasarima secenek satiri acik girildi")
	# Kutu kapali: kucukler durur, eylemde isaret yok.
	main._ask_rearrange()
	main._rearrange_drop.button_pressed = false
	main._begin_rearrange()
	_check(main._rearrange_job != null and not main._rearrange_job.drop_small and not main._rearrange_asking, "kutu kapaliyken plan baslamadi")
	main._refresh()
	_check(main._rearrange_row.visible and not main._rearrange_opts.visible, "plan baslayinca secenek satiri kalkmadi")
	var guard := 0
	while main._rearrange_job != null and guard < 2000:
		main._rearrange_tick()
		guard += 1
	if main._rearranged():
		_check(not (main._ops[0] as Dictionary).has("drop_small"), "kutu kapaliyken eylem kucukleri sokuyor")
		main._refresh()
		_check(not main._rearrange_note.text.contains("küçük modül"), "kutu kapaliyken not kucuklerden soz ediyor: %s" % main._rearrange_note.text)
		_check(main._dst().droppable_small().size() == 6, "kutu kapaliyken kucukler taslaktan cikti")
		main._design_undo()
		main._refresh()
	_check(main._ops.is_empty(), "deneme: taslak bosalmadi")
	# Kutu her seferinde isaretli gelir; isaretliyken kucukler plana girmez.
	main._ask_rearrange()
	_check(main._rearrange_asking and main._rearrange_drop.button_pressed, "kutu yeniden isaretli gelmedi")
	# Secenek acikken ileri al (Ctrl+Y) geri alinan duzenlemeyi getirmez.
	_check(not main._redo.is_empty(), "deneme: ileri alinacak bir sey yok")
	main._refresh()
	_check(main._redo_button.disabled, "secenek acikken ileri al dugmesi acik")
	main._design_redo()
	_check(main._ops.is_empty() and main._rearrange_asking, "secenek acikken ileri al calisti")
	main._begin_rearrange()
	_check(main._rearrange_job != null and main._rearrange_job.drop_small, "kutu isaretliyken plan kucuklerle basladi")
	_check(main._rearrange_job.total == before - 1 - 8 - 6, "plana giren modul sayisi: %d" % main._rearrange_job.total)
	guard = 0
	while main._rearrange_job != null and guard < 2000:
		main._rearrange_tick()
		guard += 1
	_check(main._rearranged() and bool((main._ops[0] as Dictionary).get("drop_small", false)), "kucuk soken plan taslaga girmedi")
	_check(main._toast.text.begins_with("⇄ Yeniden düzenlendi") and main._toast_detail.contains("6 küçük modül sökülecek"),
		"plan sonu bildirimi kucukleri soylemedi: %s / %s" % [main._toast.text, main._toast_detail])
	main._refresh()
	var wn: String = main.content.get_module("warehouse").short_name
	var sn: String = main.content.get_module("solar").short_name
	_check(main._rearrange_note.visible and main._rearrange_note.text.contains("6 küçük modül sökülüyor (4 %s, 2 %s)" % [wn, sn]),
		"not sokulecek kucukleri tur tur yazmadi: %s" % main._rearrange_note.text)
	_check(main._dst().droppable_small().is_empty(), "taslakta hala kucuk modul var")
	_check(sim.modules.size() == before and sim.droppable_small().size() == 6, "kabulden once gercek us degisti")
	# Geri al kucukleri geri getirir; ileri al yine soker.
	main._design_undo()
	_check(main._dst().droppable_small().size() == 6, "geri al kucukleri geri getirmedi")
	main._design_redo()
	_check(main._dst().droppable_small().is_empty(), "ileri al kucukleri yeniden sokmedi")
	# Kabul: gercek uste kucukler sokulur, bedelleri depoya doner.
	var struct0 := sim.amount_of("struct")
	var want := {}
	for m: Sim.StationModule in main._dst().modules:
		want[m.id] = [m.def_id, m.x, m.y, m.foot_dir]
	main._accept_design_go()
	_check(not main.design, "kabul tasarimdan cikarmadi")
	_check(main._toast.text.contains("yeniden düzenlendi") and main._toast_detail.contains("6 küçük modül söküldü"),
		"kabul bildirimi kucukleri soylemedi: %s / %s" % [main._toast.text, main._toast_detail])
	var real: Sim = main.st()
	var got := {}
	var kinds := {}
	for m: Sim.StationModule in real.modules:
		got[m.id] = [m.def_id, m.x, m.y, m.foot_dir]
		kinds[m.def_id] = int(kinds.get(m.def_id, 0)) + 1
	_check(got == want, "kabulden sonra gercek us taslakla ayni degil")
	_check(not kinds.has("warehouse") and not kinds.has("solar") and int(kinds.get("warehouse_2", 0)) == 1
		and int(kinds.get("solar_2", 0)) == 1 and int(kinds.get("tank_water", 0)) == 1, "kalan moduller yanlis: %s" % str(kinds))
	_check(real.amount_of("struct") > struct0, "kucuklerin bedeli depoya donmedi")
	_check(real._stays_connected_without(null, false), "kucukler sokulunce us bolundu")
	var op := {}
	for entry: Dictionary in main.replay.actions:
		var a: Dictionary = entry["action"]
		if String(a.get("type", "")) == "rearrange":
			op = a
	_check(bool(op.get("drop_small", false)), "tekrar kaydinda kucukleri sok isareti yok")
	# Sokulecek kucuk kalmadi: dugme sormadan baslar.
	main._enter_design()
	main._refresh()
	main._rearrange_button.pressed.emit()
	_check(not main._rearrange_asking and main._rearrange_job != null, "kucuk yokken secenek soruldu")
	main._stop_rearrange()
	main._cancel_design()
	_check(not main.design, "deneme: tasarimdan cikilamadi")
	print("  yeniden duzenleme + kucukleri sok: %d modulden %d modul" % [before, real.modules.size()])


## Sessiz yenileme (BaseView): buyuk uste kalici parcalar degisince (yeniden
## duzenleme kabulu, sokum) parcalar tek tek cizilmez; eski sahne ekranda kalir,
## yenisi hazir olunca yerine gecer; o sirada "Us yeniden kuruluyor" yazar
## (2026-12-29: telefonda kabulden sonra 3339 parca ayri cizilip us dakikalarca
## 2-3 kare/sn kaliyordu; 43 modulluk sokum 7 sn 1,5 kare/sn idi).
## Cagrildiginda yeniden duzenleme kabul edilmis, sahne henuz esitlenmemistir.
func _check_rebuild() -> void:
	var v: BaseView = main.view
	var real: Sim = main.st()
	v.loose_many = 5               # deneme ussu kucuk: esik yine de asilsin
	_check(not v.rebuilding(), "sahne esitlenmeden sessiz yenileme basladi")
	main._sync_view(true)
	_check(v.rebuilding(), "kabulden sonra sessiz yenileme baslamadi")
	_check(v._loose_nodes.is_empty(), "sessiz yenilemede %d parca ayri cizildi" % v._loose_nodes.size())
	_check(not v._merge_job.is_empty(), "sessiz yenilemede birlestirme isi yok")
	_check(v._held.size() == 3 and (v._held[0] as Node3D).visible and (v._held[0] as Node3D).get_child_count() > 0,
		"eski sahne ekranda tutulmuyor")
	_check(not v._modules_root.visible and not v._links_root.visible and not v._held.has(v._modules_root),
		"yeni sahne hazir olmadan gorunuyor")
	_check(v.merge_budget() == BaseView.QUIET_BUDGET_MS, "sessiz yenilemede butce %d ms" % v.merge_budget())
	_check(not main._rebuild_note.visible, "deneme: ilerleme yazisi erken gorunuyor")
	main._rebuild_tick()
	_check(main._rebuild_note.visible and main._rebuild_note.text.contains("yeniden kuruluyor"),
		"yenileme ilerlemesi yazilmadi: %s" % main._rebuild_note.text)
	_check(main._toast.text.contains("yeniden düzenlendi"), "ilerleme yazisi bildirimi ezdi: %s" % main._toast.text)
	# Bos uzay gorunumune gecip donmek gizli sahneyi one cikarmaz.
	v._set_space(true)
	_check(not (v._held[0] as Node3D).visible and not v._modules_root.visible, "bos uzayda us sahnesi gorunuyor")
	v._set_space(false)
	_check((v._held[0] as Node3D).visible and not v._modules_root.visible, "bos uzaydan donunce gizli sahne one cikti")
	# Acilisin gizle/goster'i de gorunen (eski) sahneye uygulanir.
	v.warm_stage(0)
	_check(not (v._held[0] as Node3D).visible and not v._modules_root.visible, "icerik gizlenince eski sahne gorunuyor")
	v.warm_stage(3)
	_check((v._held[0] as Node3D).visible and not v._modules_root.visible, "icerik gosterilince gizli sahne one cikti")
	var held: Node3D = v._held[0]
	var guard := 0
	while v.rebuilding() and guard < 2000:
		v._step_merge()
		guard += 1
	_check(not v.rebuilding() and v._merge_job.is_empty(), "sessiz yenileme bitmedi")
	_check(v._modules_root.visible and v._links_root.visible and v._marks_root.visible, "yeni sahne gorunmuyor")
	_check(held.is_queued_for_deletion(), "eski sahne kaldirilmadi")
	_check(v._merged_node != null and v._merged_node.get_parent() == v._modules_root and v._merged_node.mesh == v._merged_mesh
		and v._merged_mesh.get_surface_count() > 0, "yeni birlesik ag sahnede degil")
	_check(v._loose_nodes.is_empty(), "yenilemeden sonra ayri parca kaldi")
	main._rebuild_tick()
	_check(not main._rebuild_note.visible, "yenileme bitince ilerleme yazisi kalkmadi")
	# Degisiklik yokken sahne tutulmaz.
	main._sync_view(true)
	_check(not v.rebuilding() and v._modules_root.visible, "degisiklik yokken sahne tutuldu")
	# Yalniz ekleme (yeni kurulan modul): eski ag + eklenenler hemen cizilir.
	var spot := Vector2i(0, 0)
	for y in range(-30, 30):
		for x in range(1, 30):
			if spot == Vector2i(0, 0) and real.place_error(x, y, "warehouse") == Sim.PlaceError.OK:
				spot = Vector2i(x, y)
	_check(spot != Vector2i(0, 0), "deneme: ambar yeri yok")
	real._spawn_built("warehouse", spot.x, spot.y)
	var extra: Sim.StationModule = real.module_at(spot.x, spot.y)
	real._recalc_station()
	main._layout_key = ""
	main._sync_view(true)
	_check(not v.rebuilding() and v._modules_root.visible and not v._loose_nodes.is_empty(),
		"ekleme sessiz yenilemeye girdi (ayri %d)" % v._loose_nodes.size())
	_finish_merge()
	# Sokum (tasarim disinda): hepsi "yeni" parca; ayri cizilmez, eski sahne kalir.
	_check(real.apply_action({ "type": "remove", "module": extra.id }), "deneme: ambar sokulemedi")
	main._layout_key = ""
	main._sync_view(true)
	_check(v.rebuilding() and v._loose_nodes.is_empty(), "sokumde sessiz yenileme baslamadi (ayri %d)" % v._loose_nodes.size())
	main._rebuild_tick()
	_check(main._rebuild_note.visible, "sokumde ilerleme yazilmadi")
	# Degisiklik geri alindi (ayni yere ayni modul): eski ag aynen gecerli, hemen gosterilir.
	real._spawn_built("warehouse", spot.x, spot.y)
	var again: Sim.StationModule = real.module_at(spot.x, spot.y)
	real._recalc_station()
	main._layout_key = ""
	main._sync_view(true)
	_check(not v.rebuilding() and v._merge_job.is_empty() and v._loose_nodes.is_empty() and _station_surfaces() > 0,
		"eski aga donen yerlesim hemen gosterilmedi")
	# Yine sokum; arada BASKA bir degisiklik gelir: is bastan baslar, eski sahne yine ekranda.
	_check(real.apply_action({ "type": "remove", "module": again.id }), "deneme: ambar ikinci kez sokulemedi")
	main._layout_key = ""
	main._sync_view(true)
	_check(v.rebuilding(), "deneme: ikinci sokumde sahne tutulmadi")
	held = v._held[0]
	var job_key := String(v._merge_job.get("key", ""))
	var spot2 := Vector2i(0, 0)
	for y in range(-30, 30):
		for x in range(1, 30):
			if spot2 == Vector2i(0, 0) and Vector2i(x, y) != spot and real.place_error(x, y, "warehouse") == Sim.PlaceError.OK:
				spot2 = Vector2i(x, y)
	_check(spot2 != Vector2i(0, 0), "deneme: ikinci ambar yeri yok")
	real._spawn_built("warehouse", spot2.x, spot2.y)
	var other: Sim.StationModule = real.module_at(spot2.x, spot2.y)
	real._recalc_station()
	main._layout_key = ""
	main._sync_view(true)
	_check(v.rebuilding() and v._held[0] == held and v._loose_nodes.is_empty() and String(v._merge_job.get("key", "")) != job_key,
		"arada gelen degisiklik sessiz yenilemeyi bozdu")
	# Cok uzun tutulduysa sonraki degisiklikte birakilir: parcalar ayri cizilir.
	v._held_at -= BaseView.HOLD_MAX_MS + 1000
	_check(real.apply_action({ "type": "remove", "module": other.id }), "deneme: ambar ucuncu kez sokulemedi")
	main._layout_key = ""
	main._sync_view(true)
	_check(not v.rebuilding() and v._modules_root.visible and not v._loose_nodes.is_empty(),
		"suresi dolan sessiz yenileme birakilmadi")
	_check(held.is_queued_for_deletion(), "suresi dolan eski sahne kaldirilmadi")
	_finish_merge()
	_check(v._loose_nodes.is_empty() and _station_surfaces() > 0, "birlestirme bitmedi")
	# Tasarim moduna girince tutulan sahne hemen birakilir (taslak gorunmeli).
	real._spawn_built("warehouse", spot.x, spot.y)
	var third: Sim.StationModule = real.module_at(spot.x, spot.y)
	real._recalc_station()
	main._layout_key = ""
	main._sync_view(true)
	_finish_merge()
	_check(real.apply_action({ "type": "remove", "module": third.id }), "deneme: ambar dorduncu kez sokulemedi")
	main._layout_key = ""
	main._sync_view(true)
	_check(v.rebuilding(), "deneme: sokumde sahne tutulmadi")
	main._enter_design()
	main._sync_view(true)
	_check(not v.rebuilding() and v._modules_root.visible, "tasarimda sahne tutulmaya devam etti")
	main._cancel_design()
	main._sync_view(true)
	_finish_merge()
	# Vazgecme (yeni oyun, yukleme): eski sahne hemen kalkar.
	v._hold_layout()
	_check(v.rebuilding(), "deneme: sahne tutulamadi")
	v.cancel_rebuild()
	_check(not v.rebuilding() and v._modules_root.visible, "vazgecince eski sahne kalkmadi")
	# Baska istasyona gecilince de birakilir (eski us yeni istasyonun ustunde kalmasin).
	v._hold_layout()
	held = v._held[0]
	v._use_station(77)
	_check(not v.rebuilding() and held.is_queued_for_deletion(), "istasyon degisince eski sahne kalkmadi")
	v._use_station(0)
	# Kucuk uste (ayri cizilecek parca az) sokum sahneyi tutmaz: parcalar hemen cizilir.
	main._layout_key = ""
	main._sync_view(true)
	_finish_merge()
	v.loose_many = BaseView.LOOSE_MANY
	real._spawn_built("warehouse", spot.x, spot.y)
	var last: Sim.StationModule = real.module_at(spot.x, spot.y)
	real._recalc_station()
	main._layout_key = ""
	main._sync_view(true)
	_finish_merge()
	_check(real.apply_action({ "type": "remove", "module": last.id }), "deneme: ambar son kez sokulemedi")
	main._layout_key = ""
	main._sync_view(true)
	_check(not v.rebuilding() and v._modules_root.visible and not v._loose_nodes.is_empty(),
		"kucuk uste sokum sahneyi tuttu")
	v.loose_many = 5
	main._layout_key = ""
	main._sync_view(true)
	_finish_merge()
	main._rebuild_tick()
	# Birlestirme payi: acilista main'in verdigi; ayri parca cokken son karenin
	# yarisi (4..200 ms); yoksa 4 ms.
	v.loose_many = 0
	v._frame_ms = 300
	_check(v.merge_budget() == 150, "ayri parca cokken butce karenin yarisi degil: %d" % v.merge_budget())
	v._frame_ms = 5000
	_check(v.merge_budget() == BaseView.MERGE_BUDGET_MAX_MS, "butce ust sinirda degil: %d" % v.merge_budget())
	v._frame_ms = 2
	_check(v.merge_budget() == BaseView.MERGE_BUDGET_MS, "butce alt sinirin altinda: %d" % v.merge_budget())
	v._frame_ms = 300
	v.merge_budget_ms = 20
	_check(v.merge_budget() == 20, "acilis butcesi ezildi: %d" % v.merge_budget())
	v.merge_budget_ms = BaseView.MERGE_BUDGET_MS
	v.loose_many = BaseView.LOOSE_MANY
	_check(v.merge_budget() == BaseView.MERGE_BUDGET_MS, "ayri parca azken butce buyudu: %d" % v.merge_budget())


func _check_fillers() -> void:
	var sim: Sim = main.st()
	# Ussun dogu ucunda bos bir sira: omurga - ambar - ambar (hepsi kurulu).
	var mx := -1000
	for m: Sim.StationModule in sim.modules:
		mx = maxi(mx, int(sim.module_rect(m)["x1"]))
	var row := -1000
	for y in range(-60, 61):
		if sim.module_at(mx, y) == null:
			continue
		var free := true
		for x in range(mx + 1, mx + 5):
			if sim.zone_owner_at(x, y) != 0 or sim.foot_owner_at(x, y) != 0:
				free = false
			for a: Dictionary in sim.port_areas():
				if Sim._rect_has(a, x, y):
					free = false
		if free:
			row = y
			break
	_check(row > -1000, "dolgu denemesi icin bos sira bulunamadi")
	if row == -1000:
		return
	sim._spawn_built("truss", mx + 1, row)
	sim._spawn_built("warehouse", mx + 2, row)
	sim._spawn_built("warehouse", mx + 3, row)
	sim._recalc_station()
	var hold: Sim.StationModule = sim.module_at(mx + 1, row)
	var w1: Sim.StationModule = sim.module_at(mx + 2, row)
	var cell := Vector2i(mx + 2, row)
	main._enter_design()
	main._refresh_menu_counts()
	var truss_count: String = _count("truss")
	# 1) Ussu tutan ambar sokulur: yerinde omurga kalir.
	main._set_tool("remove")
	main._on_cell_tapped(cell)
	var left: Sim.StationModule = main._dst().module_at(cell.x, cell.y)
	_check(main._dst().get_module(w1.id) == null, "ussu tutan ambar taslakta sokulmedi")
	_check(left != null and left.def_id == "truss" and left.left and left.is_built(),
		"sokulen ambarin yerinde kurulu omurga yok")
	_check(main._toast.text.begins_with("Yerinde omurga kalır"), "kalan omurga bildirilmedi: %s" % main._toast.text)
	_check(main._change_counts() == Vector2i(0, 1), "kalan omurga eklenen modul sayildi: %s" % main._change_counts())
	_check(main._design_added_bill().is_empty(), "kalan omurga faturaya girdi: %s" % main._design_added_bill())
	main._refresh_menu_counts()
	_check(_count("truss") == truss_count, "kalan omurga menu sayisina girdi: %s" % _count("truss"))
	# Sahne: sokulen (kirmizi) once, yerindeki omurga (taslak) sonra; hucre omurgada kalir.
	var gone_at := -1
	var left_at := -1
	var entries: Array = main._layout_entries()
	for i in entries.size():
		var e: Dictionary = entries[i]
		if int(e["id"]) == w1.id and int(e["look"]) == BaseView.Look.REMOVE:
			gone_at = i
		if left != null and int(e["id"]) == left.id and int(e["look"]) == BaseView.Look.ADD:
			left_at = i
	_check(gone_at >= 0 and left_at > gone_at, "sahne girdileri: sokulen %d, kalan omurga %d" % [gone_at, left_at])
	main._sync_view(true)
	var shown: String = main.view.layout_signature()
	main.view._shown_ok = false
	main._sync_view(true)
	_check(main.view.layout_signature() == shown, "dolgulu sahne bastan kurulandan farkli")
	# 2) Kalan omurgaya dokunmak ambari geri getirir.
	main._on_cell_tapped(cell)
	_check(main._dst().get_module(w1.id) != null and main._ops.is_empty(), "kalan omurgaya dokununca ambar geri gelmedi")
	_check(main._toast.text.contains("geri getirildi"), "geri getirme bildirilmedi: %s" % main._toast.text)
	# 3) Ussu tutan omurga sokulemez.
	main._on_cell_tapped(Vector2i(mx + 1, row))
	_check(main._dst().get_module(hold.id) != null and main._ops.is_empty(), "ussu tutan omurga sokuldu")
	_check(main._toast.text.begins_with("Sökülemez: üs ikiye bölünür"), "omurga reddi bildirilmedi: %s" % main._toast.text)
	# 4) Yeniden sok, kalan omurganin ustune tank kur.
	main._on_cell_tapped(cell)
	main._set_tool("tank_water")
	_check(not main._valid_cells().has(cell), "dolu hucre konabilir hucrelerde")
	main._on_cell_tapped(cell)
	var over: Sim.StationModule = main._dst().module_at(cell.x, cell.y)
	_check(over != null and over.def_id == "tank_water", "kalan omurganin ustune tank kurulamadi: %s" % main._toast.text)
	_check(main._toast.text.begins_with("Üstüne kuruldu"), "ustune kurma bildirilmedi: %s" % main._toast.text)
	_check(main._change_counts() == Vector2i(1, 1), "ustune kurmada sayilar: %s" % main._change_counts())
	# Ayni tur ustune konmaz; dolgu olmayan hucre doludur.
	main._set_tool("truss")
	var n_ops: int = main._ops.size()
	main._on_cell_tapped(Vector2i(mx + 1, row))
	main._on_cell_tapped(Vector2i(mx + 3, row))
	_check(main._ops.size() == n_ops, "dolu hucreye omurga kondu")
	# Ustune kurulamayan arac: neden metni bos olmamali, taslak degismemeli.
	main._set_tool("habitat")
	var can: bool = main._dst().can_place_any(mx + 1, row, "habitat")
	main._on_cell_tapped(Vector2i(mx + 1, row))
	_check((main._ops.size() > n_ops) == can, "ustune kurma kurali ile dokunus uyusmuyor")
	_check(can or main._why_not(Vector2i(mx + 1, row), "habitat") != "", "neden metni bos")
	if main._ops.size() > n_ops:
		main._design_undo()
	# 5) Kabul: gercek us taslakla ayni olur.
	var want := {}
	for m: Sim.StationModule in main._dst().modules:
		want[m.id] = m.def_id
	main._accept_design_go()
	_check(not main.design, "kabul tasarimdan cikarmadi")
	var real: Sim = main.st()
	var got := {}
	for m: Sim.StationModule in real.modules:
		got[m.id] = m.def_id
	_check(got == want, "kabul edilen us taslaktan farkli")
	var tank: Sim.StationModule = real.module_at(cell.x, cell.y)
	_check(tank != null and tank.def_id == "tank_water" and not tank.is_built(), "kabulden sonra tank insaat sirasinda degil")
	_check(real.get_module(w1.id) == null, "kabulden sonra ambar duruyor")
	_check(real._stays_connected_without(null, false), "kabulden sonra us bolunmus")


## Tasarimda taslak modul eklenince sahne bastan kurulmaz, yalniz eklenen
## cizilir (BaseView._add_to_layout); konabilir hucreler de yalniz yeni modulun
## cevresinde yeniden denetlenir (Sim.placeable_next). Ikisi de bastan kurulan
## / hesaplananla ayni olmali.
func _check_layout_add() -> void:
	var v: BaseView = main.view
	# Cok hucreli boylar deneme ussunde kilitli. Dirsekler (cok hucreli modulun
	# kenar hucresine gelen baglanti) de denensin diye Ambar II'nin kilitleri
	# bu denetim boyunca kaldirilir.
	var big: ContentDb.ModuleDef = main.content.get_module("warehouse_2")
	var locks: Array = [big.requires_license, big.requires_research, big.requires_anywhere]
	big.requires_license = ""
	big.requires_research = ""
	big.requires_anywhere = ""
	main._sync_view(true)
	var adds0: int = v.layout_adds
	var placed := 0
	var returns := 0
	for mid: String in ["warehouse", "truss", "solar", "warehouse_2", "warehouse", "battery", "warehouse_2",
			"radiator", "tank_water", "habitat"]:
		if main._dst().quick_block(mid) != Sim.PlaceError.OK:
			continue
		# Daha once secilmis tipe donus: arada baska tipler kuruldu, saklanan
		# yanit yalniz onlarin cevresinde yenilenir (bastan hesaplanmaz).
		var back: bool = main._valid_states.has(mid)
		main._set_tool(mid)
		main._sync_view()
		if back:
			returns += 1
			_check(bool(main._valid_states[mid]["grown"]), "%s: tipe donuste saklanan yanit kullanilmadi" % mid)
			_check(_cells_text(main._valid_states[mid]["cells"]) == _cells_text(main._dst().placeable_cells(mid)),
				"%s: tipe donuste konabilir hucreler bastan hesaplanandan farkli" % mid)
		var builds0: int = v.layout_builds
		if not main._auto_place(mid):
			continue
		main._sync_view()
		placed += 1
		_check(v.layout_builds == builds0, "%s: taslak modul eklenince sahne bastan kuruldu" % mid)
		_check(bool(main._valid_states[mid]["grown"]), "%s: art arda yerlestirmede hucreler bastan hesaplandi" % mid)
		_check(_cells_text(main._valid_states[mid]["cells"]) == _cells_text(main._dst().placeable_cells(mid)),
			"%s: konabilir hucreler bastan hesaplanandan farkli" % mid)
		var inc: String = v.layout_signature()
		v._shown_ok = false
		main._sync_view(true)
		_check(v.layout_signature() == inc, "%s: eklemeyle guncellenen sahne bastan kurulandan farkli" % mid)
	_check(placed >= 7, "sahne ekleme denemesinde yerlestirme az: %d" % placed)
	_check(returns >= 2, "tipe donus denenmedi: %d" % returns)
	_check(v._shown_spurs.size() > 0, "dirsek olusmadi: deneme cok hucreli modulun baglantisini olcmuyor")
	_check(v.layout_adds - adds0 >= placed, "sahne ekleme yolu kullanilmadi")
	# Geri al: modul sahneden kalkar (bastan kurulur), hucreler yine dogru.
	var n: int = v._shown.size()
	main._design_undo()
	main._sync_view()
	_check(v._shown.size() < n, "geri alinca taslak modul sahneden kalkmadi")
	_check(_cells_text(main._valid_cells()) == _cells_text(main._dst().placeable_cells(main._tool)),
		"geri aldiktan sonra konabilir hucreler farkli")

	# Sokulecek modulun hucresine yeni taslak: hucre listede sonra gelen
	# (sokulen) girdide kalir ve baglantilar ona gore cizilir; ekleme yolu bunu
	# kendisi cizmemeli, bastan kurmali. Deneme ussunde modul sokulemedigi icin
	# (us bolunur) girdiler elle kurulur: bir gercek modul "sokulecek" yapilir,
	# hucresine taslak omurga eklenir.
	var base: Array = main._layout_entries()
	var pick := -1
	for i in base.size():
		var e: Dictionary = base[i]
		if int(e["look"]) == BaseView.Look.OK and not e.has("cells") and String(e["def"]) != "control":
			pick = i
	_check(pick >= 0, "sokulecek gercek modul girdisi bulunamadi")
	if pick >= 0:
		var gone: Dictionary = (base[pick] as Dictionary).duplicate(true)
		gone["look"] = BaseView.Look.REMOVE
		base.remove_at(pick)
		base.append(gone)
		v.show_layout(base, main._focus, "")
		var ghost := { "id": 999999, "def": "truss", "art": main.content.get_module("truss").base_id(),
			"x": int(gone["x"]), "y": int(gone["y"]), "look": BaseView.Look.ADD }
		var more: Array = base.duplicate()
		more.insert(more.size() - 1, ghost)
		var builds1: int = v.layout_builds
		v.show_layout(more, main._focus, "")
		_check(v.layout_builds == builds1 + 1, "sokulenin hucresine konan taslak eklemeyle cizildi (bastan kurulmali)")
		var got: String = v.layout_signature()
		v._shown_ok = false
		v.show_layout(more, main._focus, "")
		_check(v.layout_signature() == got, "sokulenin yerine konan taslakta sahne bastan kurulandan farkli")
		v._shown_ok = false
		main._sync_view(true)
	big.requires_license = String(locks[0])
	big.requires_research = String(locks[1])
	big.requires_anywhere = String(locks[2])


func _cells_text(cells: Array) -> String:
	var keys: Array = []
	for c: Vector2i in cells:
		keys.append(c.y * 100000 + c.x)
	keys.sort()
	return str(keys)


func _check_night_shader() -> void:
	var view = main.view
	var keep: float = view._daylight
	var win := ModuleArt.mat("win") as StandardMaterial3D
	var strip := ModuleArt.mat("strip") as StandardMaterial3D
	for light in [1.0, 0.0, 0.6, 1.0]:
		view._daylight = light
		view._apply_daylight()
		_check(win.emission_enabled and strip.emission_enabled,
			"isik %.1f: pencere/serit parlama ozelligi kapandi (shader degisir)" % light)
		_check((win.emission_energy_multiplier > 0.0) == (light < 0.99) and (strip.emission_energy_multiplier > 0.0) == (light < 0.99),
			"isik %.1f: parlama gucu isiga uymuyor (pencere %.2f, serit %.2f)" % [light, win.emission_energy_multiplier, strip.emission_energy_multiplier])
	# Isikli butun modul malzemeleri ayni ozellik kumesinde: tek shader'i paylasir.
	for name in ModuleArt._mats.keys():
		var m := ModuleArt._mats[name] as StandardMaterial3D
		if m == null or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			continue
		_check(m.emission_enabled and m.albedo_texture != null,
			"isikli malzeme ortak shader'dan ayrisiyor: %s" % name)
		if name != "win" and name != "strip":
			_check(m.emission_energy_multiplier == 0.0, "parlamayan malzeme parliyor: %s" % name)
	view._daylight = keep
	view._apply_daylight()


func _check_plus_in_menu() -> void:
	var sim: Sim = main.sim
	var w: Sim = sim.world()
	var row: Array = []
	for e in main._prod_rows:
		if String(e[1]) == "foundry":
			row = e
	var plus: Button = null
	for e in main._quick_buttons:
		if String(e[1]) == "foundry" and main._on_info_page(e[0]):
			plus = e[0]
	_check(not row.is_empty() and plus != null, "Imalat sayfasinda dokumhane satiri kurulmamis")
	if row.is_empty() or plus == null:
		return
	main._filter_palette()
	_check(not bool(main._palette_ok.get("foundry", false)) and not sim.unlock_near("foundry"),
		"test kosulu: dokumhane menude (kilidi uzak olmali)")
	_check(not (row[2] as Control).visible and not plus.visible,
		"menude olmayan dokumhane Imalat'ta gorunuyor: satir %s, + %s" % [(row[2] as Control).visible, plus.visible])
	var keep := { "mal_casting": w.research.get("mal_casting", 0), "mad_metal": w.research.get("mad_metal", 0) }
	var had_dig: bool = w.ever_built.has("regolith_digger")
	w.research["mal_casting"] = 1
	w.research["mad_metal"] = 1
	w.ever_built["regolith_digger"] = true
	# Her karedeki yenileme (_refresh): kilidi acilan modul AYNI karede gorunur
	# (sorgu saklanmaz; pencere ya da sekme yeniden acilmadan).
	main._refresh()
	_check((row[2] as Control).visible and plus.visible,
		"kilidi yaklasan dokumhane ayni yenilemede gorunmedi: satir %s, + %s" % [(row[2] as Control).visible, plus.visible])
	main._filter_palette()
	_check(not sim.module_unlocked("foundry") and bool(main._palette_ok.get("foundry", false)),
		"tek adim uzaktaki dokumhane menude degil")
	_check((row[2] as Control).visible and plus.visible, "menude (soluk) olan dokumhanenin satiri ya da +'si yok")
	# Butun sayfalar: gorunen her "+"nin ailesi menude; menu ile ayni kural.
	for tab in main.INFO_TABS:
		main._show_info_tab(tab)
		for e in main._quick_buttons:
			if not is_instance_valid(e[0]) or not main._on_info_page(e[0]) or not (e[0] as Button).is_visible_in_tree():
				continue
			var fam: Array = main._family(String(e[1]))
			_check(fam.any(func(mid: Variant) -> bool: return bool(main._palette_ok.get(String(mid), false))),
				"%s sayfasinda menude olmayan modulun +'si var: %s" % [tab, String(e[1])])
	for mid in main._palette_ok.keys():
		_check(bool(main._palette_ok[mid]) == main._menu_ok(String(mid), main.st()), "menu kurali ayrisiyor: " + String(mid))
	main._show_info_tab("uretim")
	_check(plus.visible, "test kosulu: kilit geri gelmeden once dokumhane +'si gorunmuyor")
	for k in keep.keys():
		if int(keep[k]) == 0:
			w.research.erase(k)
		else:
			w.research[k] = keep[k]
	if not had_dig:
		w.ever_built.erase("regolith_digger")
	main._refresh()
	_check(not (row[2] as Control).visible and not plus.visible,
		"kilit geri gelince dokumhane ayni yenilemede gizlenmedi: satir %s, + %s" % [(row[2] as Control).visible, plus.visible])
	main._filter_palette()


func _check_plus() -> void:
	var sim: Sim = main.sim
	main._build_open("warehouse")
	var gid: String = main._group_of("warehouse")
	_check(main.design and main._open_group == gid, "+ depo menusunu acmadi")
	# "En buyukler" kipinde isaret ailenin listelenen boyundadir; sekmelerle
	# (kutu kapali) secili boydakinde.
	_check(main.big_only and main._mark_frame.get_parent() == main._palette_buttons[main._big_of("warehouse")],
		"ambar satiri isaretli degil")
	main._set_big_only(false)
	main._set_group_tier(gid, 1)
	_check(main._mark_frame.get_parent() == main._palette_buttons["warehouse"], "kucuk sekmede ambar satiri isaretli degil")
	main._set_group_tier(gid, 2)
	_check(main._mark_frame.get_parent() == main._palette_buttons["warehouse_2"], "buyuk boya gecince isaret gecmedi")
	main._set_group_tier(gid, 1)
	var auto: bool = main.auto_place
	main.auto_place = true
	(main._palette_buttons["warehouse"] as Button).pressed.emit()
	_check(main._ops.size() > 0 and main._open_group == gid, "secince modul konmadi ya da menu kapandi")
	(main._palette_buttons["warehouse"] as Button).pressed.emit()
	_check(main._change_counts().x >= 2, "ayni modul art arda konmadi")
	main.auto_place = auto
	main._set_big_only(true)
	_check(main._open_group == gid, "kutu degisince menu kapandi")
	_check(main._mark_frame.get_parent() == main._palette_buttons[main._big_of("warehouse")], "kutu isaretlenince isaret listelenen boya gecmedi")
	var n: int = sim.modules.size()
	main._accept_design()
	if main._confirm.visible:
		main._on_confirm_ok()
	_check(sim.modules.size() > n and not main.design, "onay modulu eklemedi")
	_check(main._info.visible and main._info_tab == "depo" and main._return_to.is_empty(), "onaydan sonra Depo sayfasina donulmedi")
	while sim.modules.size() > n:
		sim._do_remove(sim.modules[sim.modules.size() - 1].id)
	# Alt cubuktan girilen tasarim usse doner.
	main._close_info()
	main._enter_design()
	main._cancel_design()
	_check(not main._info.visible, "kalemle girilen tasarim bilgi penceresi acti")
	main._open_info("depo")
