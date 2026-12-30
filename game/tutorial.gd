## Egitim rehberi: istasyonda eksik olan kilit modulu bulur, konusma
## balonunda kisaca anlatir ve basilacak dugmeyi isaretler. Adim, arayuzun
## o anki durumundan cikarilir (pencere acik mi, hangi sekme, modul sirada mi);
## oyuncu baska yere gidip donse de rehber kaldigi yeri bulur.
## Balon: "Eğitimi bitir ✗" ve "Düğmeyi göster" (ya da "Devam ›").
extends Control

const ACCENT := Color(1.0, 0.48, 0.10)

## Sirayla denetlenen kilit moduller: [modul, neden eksik (tek cumle)].
const GOALS := [
	["thruster", "İtici yok: istasyon her gün biraz alçalıyor. İtici irtifayı korur."],
	["solar", "Güneş paneli yok: güç üretilmiyor."],
	["battery", "Batarya yok: Dünya'nın gölgesinde güç kesilir."],
	["radiator", "Radyatör yok: ısı atılamazsa modüller durur."],
	["robot_station", "Robot istasyonu yok: inşaatları robotlar yapar."],
	["tank_water", "Su tankı yok: itici yakıtı sudan üretilir."],
	["electrolyzer", "Yakıt ünitesi yok: suyu itici yakıta ve oksijene çevirir."],
	["tank_cryo", "Kriyo tank yok: üretilen yakıt burada saklanır."],
]

var main: Node                 ## game/main.gd
var phase := ""                ## intro | find | after | auto | end
var goal := ""                 ## modul id (find, after)
var auto_taught := false       ## otomatik siparis bir kez anlatilir

var _bubble: PanelContainer
var _who: Label
var _reason: Label
var _step: Label
var _end_button: Button
var _go_button: Button
var _target: Control
var _target_key := ""
var _flash := 0.0              ## "Düğmeyi göster": guclu nabiz suresi
var _clock := 0.0
var _sig := ""
var _primary_go := Callable()   ## birincil dugmenin o anki isi
var K: Dictionary = {}          ## main.gd sabitleri (yazi boylari, semboller, sekmeler)


func build() -> void:
	K = main.get_script().get_script_constant_map()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 55
	visible = false
	_bubble = main._panel()
	_bubble.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.15, 0.97)
	sb.border_color = ACCENT
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	_bubble.add_theme_stylebox_override("panel", sb)
	add_child(_bubble)
	var box: VBoxContainer = main._vbox(8)
	_bubble.add_child(main._margin(box, 24, 18))
	_who = main._label(K.FONT_SMALL, ACCENT)
	_who.text = "☺ Rehber"
	box.add_child(_who)
	_reason = main._label(K.FONT_BASE)
	_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_reason)
	_step = main._label(K.FONT_SMALL, Color(1.0, 0.78, 0.55))
	_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_step)
	var row: HBoxContainer = main._hbox(10)
	box.add_child(row)
	_end_button = main._button("Eğitimi bitir ✗", finish)
	_end_button.add_theme_font_size_override("font_size", K.FONT_SMALL)
	_end_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_end_button)
	_go_button = main._button("Düğmeyi göster", _primary)
	_go_button.theme_type_variation = "PrimaryButton"
	_go_button.add_theme_font_size_override("font_size", K.FONT_SMALL)
	_go_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_go_button)


## Yeni oyunda: karsilama balonu.
func begin() -> void:
	phase = "intro"
	goal = ""
	_sig = ""


## Kayitli bir oyuna donuste: karsilamasiz, eksik degerlendirmesinden.
func resume() -> void:
	phase = ""
	goal = ""
	_sig = ""


func finish() -> void:
	phase = ""
	goal = ""
	visible = false
	main._tutorial_closed()


func active() -> bool:
	return main.tutorial


## Siradaki eksik kilit modul ("" = hepsi var ya da kurulamaz).
func next_goal() -> String:
	var here = main.st()
	if here.site_kind() != "leo":
		return ""
	for g in GOALS:
		var mid := String(g[0])
		if here.has_module_type(mid):
			continue
		if here.quick_block(mid) != Sim.PlaceError.OK:
			continue
		return mid
	return ""


func _goal_reason(mid: String) -> String:
	for g in GOALS:
		if String(g[0]) == mid:
			return String(g[1])
	return ""


# ------------------------------------------------------------------ adim ---

## Simdiki adim: [neden, yapilacak, hedef dugme ya da null, birincil dugme
## yazisi, birincil dugmenin isi].
func _current() -> Array:
	var here = main.st()
	if phase == "":
		goal = next_goal()
		phase = "find" if goal != "" else "end"
	if phase == "find" and here.has_module_type(goal):
		phase = "after"
	match phase:
		"intro":
			return ["Hoş geldin! Görevin: alçak yörüngede kalıcı bir üs kurmak ve kasayı dengede tutmak.",
				"Eksikleri tek tek göstereceğim; basman gereken düğme turuncu çerçevede.",
				null, "Başla ›", _advance.bind("")]
		"find":
			return _find_step(goal)
		"after":
			return _after_step()
		"auto":
			return _auto_step()
		_:
			return ["Temel üs kuruldu %s Şimdi kasayı dengede tut: gelir giderden fazla olsun." % K.SYM_OK,
				"Gerisini sen keşfet: \"?\" düğmeleri ve uzun basma açıklama verir.",
				null, "Bitir ✓", finish]


func _advance(to: String) -> void:
	phase = to
	_sig = ""


## Modulu kurdurmak icin: bilgi penceresini ac, sekmeye gec, "+"ya bas.
func _find_step(mid: String) -> Array:
	var d = main.content.get_module(mid)
	var reason := _goal_reason(mid)
	if main.design:
		return _design_step(d, reason)
	if K.WORK_MODS.has(d.base_id()):
		return _work_step(d, reason)
	var btn: Button = null
	var tab := ""
	for e in main._quick_buttons:
		if String(e[1]) != mid or not is_instance_valid(e[0]):
			continue
		for t in K.INFO_TABS:
			if (main._info_pages[t] as Control).is_ancestor_of(e[0]):
				tab = t
				btn = e[0]
				break
		if btn != null:
			break
	if btn == null:
		# Depo sayfasinin kurma dugmeleri sayfa ilk acilinca olusur.
		tab = "depo" if d.category == "storage" else ("yakit" if K.FUEL_MODS.has(d.base_id())
			else ("maden" if ["mining", "refining"].has(d.category)
			else ("uretim" if K.PRODUCTION_CATS.has(d.category) else "")))
	if tab == "":
		return [reason, "Tasarım ekranında %s ekle." % d.display_name, main._design_bar_button, "Düğmeyi göster", _on_go]
	var tab_name := String(K.INFO_TAB_NAMES[tab])
	if not main._info.visible and not main.ib_open:
		return [reason, "Bilgi kutusunu aç.", main._ib_toggle, "Düğmeyi göster", _on_go]
	if not main._info.visible:
		var opener: Control = main._credits
		var how := "Kredi satırına dokun: bilgi penceresi açılır."
		if tab == "enerji":
			opener = main._power
			how = "%s Güç satırına dokun: \"%s\" sayfası açılır." % [K.SYM_POWER, tab_name]
		elif tab == "yorunge":
			opener = main._clock
			how = "İrtifa satırına dokun: \"%s\" sayfası açılır." % tab_name
		return [reason, how, opener, "Düğmeyi göster", _on_go]
	if main._info_tab != tab:
		return [reason, "\"%s\" sekmesine geç." % tab_name, main._info_tab_buttons[tab], "Düğmeyi göster", _on_go]
	if btn == null:
		return [reason, "Sayfada %s satırını bul." % d.short_name, null, "Düğmeyi göster", _on_go]
	return [reason, "%s satırındaki + düğmesine bas: tasarım ekranı açılır." % d.short_name, btn, "Düğmeyi göster", _on_go]


## Tasarim ekraninda: menuden sec, gerekirse yerlestir, ✓ ile bitir.
func _design_step(d, reason: String) -> Array:
	var gid: String = main._group_of(d.id)
	if main._dst().has_module_type(d.id):
		return [reason, "Yerine kondu. ✓ ile onayla: modül inşaat sırasına girer.", main._accept_button, "Düğmeyi göster", _on_go]
	if main._open_group == gid:
		return [reason, "\"%s\" satırına dokun." % d.short_name, main._palette_buttons[d.id], "Düğmeyi göster", _on_go]
	if main._tool == d.id and not main.auto_place:
		return [reason, "Yeşil karelerden birine dokun: modül oraya konur.", null, "Düğmeyi göster", _on_go]
	return [reason, "\"%s\" menüsünü aç." % main._group_title(gid), main._group_buttons[gid], "Düğmeyi göster", _on_go]


## Is gucu modulleri (Yasam, Robot Istasyonu): Bilim > Yorunge sekmesindeki
## is gucu akordeonunda kurulur.
func _work_step(d, reason: String) -> Array:
	if not main._sci_open:
		return [reason, "Bilim düğmesine bas: \"Yörünge\" sekmesinde iş gücü bölümü var.", main._sci_button,
			"Düğmeyi göster", _on_go]
	if main._sci_tab != "Y":
		return [reason, "\"Yörünge\" sekmesine geç.", main._sci_tabs["Y"], "Düğmeyi göster", _on_go]
	var v: Dictionary = main._sci_work
	if not (v["body"] as Control).visible:
		return [reason, "\"+ İş gücü\" satırına dokun: bölüm açılır.", v["fold"], "Düğmeyi göster", _on_go]
	for e in v["rows"]:
		if String(e[1]) == d.id:
			return [reason, "%s satırındaki + düğmesine bas: tasarım ekranı açılır." % d.short_name, e[2],
				"Düğmeyi göster", _on_go]
	return [reason, "Bölümde %s satırını bul." % d.short_name, null, "Düğmeyi göster", _on_go]


## Bilim ekrani yalniz is gucu modulu kurdurulurken rehberi gizlemez.
func _work_goal() -> bool:
	return phase == "find" and goal != "" and K.WORK_MODS.has(main.content.get_module(goal).base_id())


## Kurma emrinden sonra: malzeme depoda mi, yolda mi, siparis mi gerekiyor?
func _after_step() -> Array:
	var here = main.st()
	var d = main.content.get_module(goal)
	var short: Dictionary = here.shortfall()
	var head := "%s %s inşaat sırasında." % [K.SYM_OK, d.display_name]
	var next := _advance.bind("auto" if not auto_taught else "")
	# Insaat kutusu istasyon kutusunda; bilgi penceresi acikken onun altinda kalir.
	var queue_box: Control = null if main._info.visible else (main._build_box if main.ib_open else main._mini_build)
	if short.is_empty():
		if here.orders.is_empty():
			return [head + " Gerekli yapı taşları depodan inşaat alanına taşınıyor.",
				"Robotlar kurunca çalışmaya başlar. Sıra burada görünür.", queue_box, "Devam ›", next]
		return [head + " Eksik yapı taşları sipariş edildi %s" % K.SYM_SHIP,
			"Roket yanaşınca malzeme depoya iner, robotlar kurar.", queue_box, "Devam ›", next]
	if here.comp_auto_buys():
		return [head + " Depoda eksik yapı taşı var: %s" % main._blocks_short(short),
			"Otomatik sipariş açık: eksikler kendiliğinden ısmarlanır (oyun akarken).", null, "Devam ›", next]
	return [head + " Depoda eksik yapı taşı var: %s. Sipariş listesine eklendi." % main._blocks_short(short),
		"\"%s\" düğmesine bas: siparişi gönder." % main._hud_order_button.text.replace("\n", " "),
		main._hud_order_button, "Düğmeyi göster", _on_go]


## Otomatik siparis ayari: Depo sayfasindaki anahtar (bir kez anlatilir).
func _auto_step() -> Array:
	var reason := "Yapı taşlarını otomatik sipariş edebilirsin: eksik kalınca kendiliğinden ısmarlanır."
	var done := _advance_auto
	if not main._info.visible and not main.ib_open:
		return [reason, "Bilgi kutusunu aç.", main._ib_toggle, "Düğmeyi göster", _on_go]
	if not main._info.visible:
		return [reason, "Kredi satırına dokun: bilgi penceresi açılır.", main._credits, "Düğmeyi göster", _on_go]
	if main._info_tab != "depo":
		return [reason, "\"Depo\" sekmesine geç.", main._info_tab_buttons["depo"], "Düğmeyi göster", _on_go]
	var on: bool = main.st().auto_comp_buy
	return [reason, ("Bu düğme açar ya da kapatır; şu an açık %s" % K.SYM_OK) if on
		else "Bu düğmeye bas: otomatik sipariş açılır.", main._auto_comp_button, "Devam ›", done]


func _advance_auto() -> void:
	auto_taught = true
	main._tutorial_saved()
	_advance("")


func _on_go() -> void:
	_flash = 2.0
	if _target != null and is_instance_valid(_target) and main._info_scroll.is_ancestor_of(_target):
		main._info_scroll.ensure_control_visible(_target)


# ------------------------------------------------------------- yenileme ---

func _hidden_now() -> bool:
	return main._main_menu.visible or (main.design and phase != "find") or main._map.visible or main._confirm.visible \
		or main._help.visible or (main._sci != null and main._sci.visible and not _work_goal()) \
		or main._ship_open != 0


func _process(delta: float) -> void:
	if main == null or not main.tutorial or main.sim == null:
		visible = false
		return
	# Dis istasyonlar (asteroit) rehberin konusu degil: Safak'a donunce surer.
	if _hidden_now() or main.st().site_kind() != "leo":
		visible = false
		return
	visible = true
	_clock += delta
	_flash = maxf(_flash - delta, 0.0)
	var s := _current()
	var t: Control = s[2]
	if t != null and (not is_instance_valid(t) or not t.is_visible_in_tree()):
		t = null
	var sig := "%s|%s|%s|%s" % [s[0], s[1], s[3], str(t.get_instance_id()) if t != null else ""]
	if sig != _sig:
		_sig = sig
		_reason.text = String(s[0])
		_step.text = String(s[1])
		_go_button.text = String(s[3])
		_primary_go = s[4]
		var key := str(t.get_instance_id()) if t != null else ""
		if key != _target_key:
			_target_key = key
			_flash = 1.6 if t != null else 0.0
			if t != null and main._info_scroll.is_ancestor_of(t):
				main._info_scroll.ensure_control_visible.call_deferred(t)
	_target = t
	_place_bubble()
	queue_redraw()


func _primary() -> void:
	if _primary_go.is_valid():
		_primary_go.call()


## Balon hedefin karsi yarisinda: hedef alttaysa ustte, ustteyse altta.
func _place_bubble() -> void:
	var w := minf(680.0, size.x - 32.0)
	_bubble.custom_minimum_size.x = w
	_bubble.size = Vector2(w, 0)
	_bubble.reset_size()
	var bh := _bubble.size.y
	var x := (size.x - w) * 0.5
	var y := size.y - bh - 24.0
	if _target != null:
		var r := _target_rect()
		if r.get_center().y > size.y * 0.5:
			y = 24.0
		x = clampf(r.get_center().x - w * 0.5, 16.0, size.x - w - 16.0)
	_bubble.position = Vector2(x, y)


## Hedefin ekrandaki dikdortgeni; bilgi penceresinin kaydirma alaninda
## gorunen kismina kirpilir.
func _target_rect() -> Rect2:
	var r := _target.get_global_rect()
	if main._info_scroll.is_ancestor_of(_target):
		r = r.intersection(main._info_scroll.get_global_rect())
	return Rect2(r.position - get_global_rect().position, r.size)


func _draw() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var r := _target_rect().grow(6.0)
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	var pulse := 0.5 + 0.5 * sin(_clock * 5.0)
	var strong := clampf(_flash, 0.0, 1.0)
	var width := 3.0 + 3.0 * pulse + 5.0 * strong
	var col := ACCENT
	col.a = 0.65 + 0.35 * pulse
	# Guclu nabiz: disa dogru buyuyen halka.
	if strong > 0.0:
		var g := r.grow(10.0 + 30.0 * fmod(_clock * 1.5, 1.0))
		var ring := ACCENT
		ring.a = 0.6 * strong * (1.0 - fmod(_clock * 1.5, 1.0))
		draw_rect(g, ring, false, 4.0)
	draw_rect(r, col, false, width)
	# Balonun kuyrugu: balondan hedefe ince cizgi ve ok ucu.
	var b := Rect2(_bubble.position, _bubble.size)
	var from := Vector2(clampf(r.get_center().x, b.position.x + 30.0, b.end.x - 30.0),
		b.end.y if r.get_center().y > b.get_center().y else b.position.y)
	var to := Vector2(r.get_center().x, r.position.y if from.y < r.position.y else r.end.y)
	if from.distance_to(to) > 20.0:
		draw_line(from, to, Color(ACCENT, 0.7), 3.0)
		var dir := (to - from).normalized()
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([to, to - dir * 18.0 + side * 9.0, to - dir * 18.0 - side * 9.0]), ACCENT)
