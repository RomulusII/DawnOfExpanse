extends SceneTree
## Arayuz ekran goruntusu araci.
##
##   godot --path . --script res://tools/screenshot.gd -- <cikti.png> [dolu] [tasarim] [don] [golge] [kizak] [menu] [anamenu] [harita] [kilit] [nea] [asteroit]
##
## Motorun kendi framebuffer'indan okur. "dolu": referans cozumun modullerini
## kurup uretime kadar isletir. "tasarim": tasarim moduna girip birkac taslak
## ekler/soker (yesil/kirmizi hayaletler). "don": kamerayi biraz dondurur.
## "golge": dolu kosuyu Dunya golgesindeki bir anda yakalar. "kizak": dolu usse
## kuzeyde bir insaat kizagi ekler ve bolgesi gorunsun diye kamerayi uzaklastirir.
## "menu": tasarim modunda paletin Enerji grubunun minik menusunu acik gosterir.
## "anamenu": ana menuyu acik birakir (yoksa kapatilir). Kayitlar okunmaz.
## "hizmenu": hiz 2x secili, acilir hiz menusu acik.
## "harita": Ay penceresi acikken haritayi acar ve Ay'i secer.
## "kilit": sigmayan su siparisiyle limani kilitler (iade dugmesi gorunur).
## "dok": iki sigmayan siparis dokun ust ve alt agzina kenetli; "dok=yaklas"
## tek gemi ustten son yaklasmada. Kamera doka yakin ve yandan bakar.
## "nea": cekirdek gemisiyle bir asteroit istasyonu kurar, tankeri yola cikarir,
## haritada baska bir adayi (takvim seridi) secili gosterir; "gemi" ile tankeri,
## "feni" ile Spektroskopi II acilip ilk M-tipi aday; "tersane" ile kizakta
## tersane (tanker); "tersane=<tur>" ya da "tersane=<tur>:<surum>" o tur ve
## surum, "kapali" ile govde kapaklari kapali.
## "lojistik" ile (nea) Lojistik ekrani: sinirlar, otomatik tanker.
## "asteroit": ayni dunyada asteroit istasyonuna gecer (kazici, rafineri, silo).
## "bilim" / "bilim=Y" / "bilim=K": bilim ekranini o sekmede acar ("kaydir=<px>"
## listeyi kaydirir). "lab" ile
## enstitu kurulur, bir cekirdek ve eklenti eklenir, birkac dugum ilerletilir.
## "insaat": birkac modul insaat sirasina girer; "insaat=liste" listeyi acar
## (eksik listesi ve bir satirin eksikleri acik).
##
## --headless ile CALISMAZ: cizim olmadan yakalanacak bir kare de yoktur.
## Sunucuda: xvfb-run -a godot --rendering-driver opengl3 --path . --script ...

var main: Node
var frame := 0
var out_path := "ui.png"
var populate := false
var design := false
var turn := false
var args_golge := false
var slipway := false
var menu := false
var main_menu := false
var map := false
var lock := false
var nea := false
var asteroid := false
var science := ""
var builds := false
var dock_shot := ""
var builds_list := false
var lab := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_path = args[0]
	populate = args.has("dolu")
	design = args.has("tasarim")
	turn = args.has("don")
	args_golge = args.has("golge")
	slipway = args.has("kizak")
	menu = args.has("menu") or Array(args).any(func(a: String) -> bool: return a.begins_with("menu="))
	main_menu = args.has("anamenu")
	map = args.has("harita") or _arg_prefix("harita=")
	lock = args.has("kilit")
	dock_shot = "yaklas" if args.has("dok=yaklas") else ("kenetli" if args.has("dok") else "")
	nea = args.has("nea")
	asteroid = args.has("asteroit")
	lab = args.has("lab")
	builds = args.has("insaat") or args.has("insaat=liste")
	builds_list = args.has("insaat=liste")
	for a in args:
		if a == "bilim":
			science = "D"
		elif a.begins_with("bilim="):
			science = a.substr(6)

	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.persist = false    # oyuncunun kayitlarini ne okur ne yazar
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	# _ready ilk karede calisir; ana menu ondan once kapatilamaz.
	if frame == 1 and not main_menu:
		main._on_continue_pressed()
	# "olcek=1.5": arayuz olcegi (varsayilan main'in kendi degeri).
	# "yenioyun": ana menude baslangic secimi acik ("anamenu" ile).
	if frame == 2 and OS.get_cmdline_user_args().has("yenioyun"):
		main._show_start_choice(true)
	# "kutu=kapali": istasyon bilgi kutusu tek satir (ayar kaydedilmez).
	if frame == 2:
		main._set_ib_open(not OS.get_cmdline_user_args().has("kutu=kapali"))
		main._set_warn_open(not OS.get_cmdline_user_args().has("uyari=kapali"))
	# "firlatma=<s>": ana menuden roket kalkisi, o saniyede durdurulmus.
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("firlatma="):
			if frame == 2:
				main._menu_center.visible = false
				main._ground.start_launch(Callable())
			main._ground.t = float(String(a).substr(9))
	# "egitim=<baslangic>[:adim]": o zorlukta yeni oyun, rehber acik; adim
	# "bilgi" bilgi penceresini rehberin istedigi sekmede acar.
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("egitim="):
			var parts := String(a).substr(7).split(":")
			if frame == 3:
				main.tutorial = true
				main._after_launch(parts[0])
				main._tutorial._advance("")
			if frame == 5 and parts.size() > 1 and parts[1] == "bilgi":
				main._open_info("enerji")
			if frame == 5 and parts.size() > 1 and parts[1] == "depo":
				main._open_info("depo")
			# "robot": rehber Robot Istasyonu adiminda, Bilim > Yorunge acik.
			if frame == 5 and parts.size() > 1 and parts[1] == "robot":
				main._tutorial.phase = "find"
				main._tutorial.goal = "robot_station"
				main._open_science_tab("Y")
			if frame == 5 and parts.size() > 1 and parts[1] == "kur":
				main._open_info("yorunge")
				main._quick_build_go("thruster")
	if frame == 2:
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("olcek="):
				main.ui_scale = float(String(a).substr(6))
				main._apply_ui_scale()
	if frame == 3 and populate:
		# Kolay baslangic: referans yerlesim kurulu gelir (dolu bir istasyonun
		# ekranda nasil gorundugunu kontrol etmek icin). Kayit yazilmaz.
		main._new_run("easy")
		main._has_run = true
		main._sync_view(true)
		if slipway:
			for a in [{ "type": "buy_license", "license": "shipbuilding" },
					{ "type": "place", "x": 1, "y": -1, "module": "truss" },
					{ "type": "place", "x": 1, "y": -2, "module": "truss" },
					{ "type": "place", "x": 1, "y": -3, "module": "slipway" },
					{ "type": "commit" }]:
				if not main.sim.apply_action(a):
					print("kizak eylemi reddedildi: %s" % str(a))
		# "boylar": boy basamaklarindan (docs/15) birer tane kurulu gelir.
		if OS.get_cmdline_user_args().has("boylar"):
			for mid in main.content.module_order:
				var d: ContentDb.ModuleDef = main.content.get_module(mid)
				d.requires_research = ""
				d.requires_anywhere = ""
				d.requires_license = ""
			for mid in ["warehouse_2", "tank_water_3", "solar_2", "radiator_3", "warehouse_4", "electrolyzer_3", "habitat_2", "electronics_fab_2", "habitat", "habitat", "habitat"]:
				if not main.sim.apply_action({ "type": "quick_build", "module": mid }):
					print("boy kurulamadi: %s" % mid)
			for m in main.sim.modules:
				m.state = Sim.ModuleState.IDLE
			main.view.dist = 260.0
			main.view._update_camera()
		# 120. tick gunesli evre, 150. tick golge evresi.
		main.sim.run_ticks(150 if args_golge else 120)
	# "odak=<modul>": kamera o tipin ilk modulune yaklasir (buyuk boy kontrolu).
	for a in OS.get_cmdline_user_args():
		if frame == 4 and String(a).begins_with("odak="):
			for m in main.sim.modules:
				if m.def_id == String(a).substr(5):
					var cs: Array = main.sim.module_cells(m)
					var c := Vector3.ZERO
					for cell in cs:
						c += BaseView.cell_to_world(cell)
					main.view.target = c / cs.size()
					main.view.dist = 75.0
					# "mesafe=N": odak cekiminde kamera uzakligi.
					for b in OS.get_cmdline_user_args():
						if String(b).begins_with("mesafe="):
							main.view.dist = float(String(b).substr(7))
					main.view.yaw = 0.5
					main.view._update_camera()
					break
	# Isik gecisi (~1.7 sn) beklenmez: golge cekimi tam karanlikta.
	if frame == 4 and args_golge:
		main.view._daylight = main.view._daylight_goal
	if frame == 4 and turn:
		main.view.yaw = 0.6
		main.view.dist = 120.0
		main.view._update_camera()
	if frame == 4 and slipway:
		main.view.dist = 300.0
		main.view.target = BaseView.cell_to_world(Vector2i(1, -8))
		main.view._update_camera()
	if frame == 4 and dock_shot != "":
		main.view.yaw = 0.9
		main.view.dist = 70.0
		main.view._update_camera()
	if frame == 5 and dock_shot != "":
		var n := 2 if dock_shot == "kenetli" else 1
		for _i in n:
			main.sim.apply_action({ "type": "order", "supplier": "earth", "items": { "water": 100000 } })
		# Yanasma oyun saatine bagli: "yaklas" yanasmanin %85'inde durur.
		var dock: int = main.content.scenario.dock_ticks
		main.sim.run_ticks(main.content.get_supplier("earth").transit_ticks + 1
			+ (dock * 85 / 100 if dock_shot == "yaklas" else dock + 1))
	if frame == 5 and lock:
		main.sim.apply_action({ "type": "order", "supplier": "earth", "items": { "water": 100000 } })
		main.sim.run_ticks(main.content.get_supplier("earth").transit_ticks + main.content.scenario.dock_ticks + 2)
	# "harita": Ay penceresi acik, kontrat dugmesi; "harita=ay|kusak|sistem":
	# Ay hatti acik (ve asteroitler bulunmus), o seviyede; "harita=kontratsiz":
	# Ay seviyesi, hat kapali.
	if frame == 5 and map:
		main.sim.tick = main.content.get_supplier("moon").opens_tick + 377
		var lv := ""
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("harita="):
				lv = String(a).substr(7)
		if lv != "" and lv != "kontratsiz":
			main.sim.credits += 100000
			main.sim.apply_action({ "type": "invest", "supplier": "moon" })
		if lv == "kusak" or lv == "sistem":
			main.sim.asteroids_found = true
			main._announced["asteroids"] = true
		main._map_level = { "ay": 1, "kontratsiz": 1, "kusak": 2, "sistem": 3 }.get(lv, 0)
		main._open_map()
	# "aysec": haritada Ay'a dokunulur (buyuk Ay, evre); "aygun=N" haritanin
	# takvimini N gun kaydirir (baska evre).
	for a in OS.get_cmdline_user_args():
		if frame == 9 and String(a).begins_with("aygun="):
			main._map.epoch_jd += float(String(a).substr(6))
	# "gok=yaw,pitch,elong": kamera goge bakar, Ay elong derecede (3B gok testi).
	for a in OS.get_cmdline_user_args():
		if frame >= 12 and String(a).begins_with("gok="):
			var g := String(a).substr(4).split(",")
			main.view.set_moon_elong(float(g[2]))
			main.view.yaw = float(g[0])
			main.view.pitch = float(g[1])
			main.view._update_camera()
	# "yardim": insaat sirasini acip "?" dugmesine basar (renkli aciklama).
	if frame == 12 and OS.get_cmdline_user_args().has("yardim"):
		main._open_builds()
	if frame == 14 and OS.get_cmdline_user_args().has("yardim"):
		for b in main._builds.find_children("*", "Button", true, false):
			if (b as Button).text == "?" and (b as Button).is_visible_in_tree():
				(b as Button).pressed.emit()
				break
	if frame == 2 and OS.get_cmdline_user_args().has("olcek3b"):
		main.get_viewport().scaling_3d_scale = 0.4
	# "kesir=F": duraklatilmis saatin tick kesri (yer izi/gok ara degeri).
	for a in OS.get_cmdline_user_args():
		if frame >= 4 and String(a).begins_with("kesir="):
			main._held_fraction = float(String(a).substr(6))
	# "tick=N": sim saati N'ye (yorunge evresi; gok, gunes, Ay).
	for a in OS.get_cmdline_user_args():
		if frame == 3 and String(a).begins_with("tick="):
			main.sim.tick = int(String(a).substr(5))
			main.sim.sunlit = Fixed.is_sunlit(main.sim.tick)
	# "aydunya": buyuk Ay Dunya'dan gorunumde.
	if frame == 12 and OS.get_cmdline_user_args().has("aydunya"):
		main._map._view_goal = 1.0
		main._map._view_k = 1.0
	if frame == 10 and OS.get_cmdline_user_args().has("aysec"):
		main._on_map_node("moon")
	for a in OS.get_cmdline_user_args():
		if frame == 11 and String(a).begins_with("aymz="):
			main._map._u_goal = MapView.U_NONE
			main._map.set_u(main._map._moon_idx() - float(String(a).substr(5)) / MapView.MZ_K)
		if frame == 12 and String(a).begins_with("aylon="):
			main._map._moon_off = Quaternion(Vector3.UP, deg_to_rad(float(String(a).substr(6)))) * main._map._moon_off
			main._map._layout_moon()
		if frame == 12 and String(a).begins_with("aylat="):
			main._map._moon_off = main._map._moon_off * Quaternion(Vector3.RIGHT, -deg_to_rad(float(String(a).substr(6))))
			main._map._layout_moon()
		if frame == 12 and a == "aydunya":
			main._map._view_goal = 1.0
			main._map._view_k = 1.0
			main._map._layout_moon()
			main._map.queue_redraw()
		if frame == 12 and a == "aygercek":
			main._map.toggle_real_date()
			main._map._date_k = 1.0
			main._map.queue_redraw()
		if frame >= 12 and String(a).begins_with("aybak="):
			var lk := String(a).substr(6).split(",")
			main._map._look = Vector2(deg_to_rad(float(lk[0])), deg_to_rad(float(lk[1])))
			main._map._layout_moon()
	if frame == 5 and (nea or asteroid):
		_nea_world()
	if frame == 20 and OS.get_cmdline_user_args().has("pil"):
		main._details.visible = true
	if frame == 12 and OS.get_cmdline_user_args().has("hedefte"):
		main._close_map()
		main._open_ship(98)
	if frame == 58 and (OS.get_cmdline_user_args().has("hedefte") or OS.get_cmdline_user_args().has("sessiz")):
		main._toast_left = 0.0
		main._toast.visible = false
		main._news.visible = false
		main._news_left = 0.0
	if frame == 58:
		# "isvakti=S": hedefteki isin animasyon saati (sn).
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("isvakti="):
				main.view._work_t = float(String(a).substr(8))
				main.view._work_since = main.view._traffic.sim_now - float(String(a).substr(8))
				main.view._update_work()

	if frame == 12 and OS.get_cmdline_user_args().has("bekle") and OS.get_cmdline_user_args().has("gemiekran"):
		main._open_ship(98)    # limani bekleyen arastirma gemisi: kamera ona kilitli
	if frame == 20 and _arg_prefix("zoom="):
		# "zoom=<sira>": haritada surekli yakinlik (0 = Dunya, 1,5 = Ay/kusak arasi).
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("zoom="):
				main._map.apply_zoom(float(String(a).substr(5)))
				main._map._pan_home = false
				main._map.pan = Vector2.ZERO
	if frame == 6 and nea and _arg_prefix("lojistik"):
		_logistics_shot()
	if frame == 30 and nea and _arg_prefix("lojistik="):
		# "lojistik=<px>": liste kaydirilmis (danisman ve tasiyicilar).
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("lojistik="):
				(main._logi_list.get_parent() as ScrollContainer).scroll_vertical = int(String(a).substr(9))
	elif frame == 6 and nea:
		main._open_map()
		if OS.get_cmdline_user_args().has("gemi"):
			main._on_map_node("ship:%d" % main.sim.ships[main.sim.ships.size() - 1].id)
		elif OS.get_cmdline_user_args().has("tersane") or _arg_prefix("tersane="):
			# Tersane: "tersane=<tur>[:<surum>]"; yoksa tanker.
			main._close_map()
			var kind := ""
			for a in OS.get_cmdline_user_args():
				if String(a).begins_with("tersane="):
					kind = String(a).substr(8)
			main.sim.research["kes_spec_water"] = 1
			var parts := kind.split(":")
			main._open_ship_designer(main.sim.module_at(2, 0).id, parts[0] if kind != "" else "tanker")
			if parts.size() > 1:
				main._sd_pick_variant(parts[1])
			# "tersane=tanker:mk1:metan": secenek de takili.
			for k in range(2, parts.size()):
				main._sd_toggle_option(parts[k])
			if OS.get_cmdline_user_args().has("kapali"):
				main._sd_hatch = 0.0
			main._sd_refresh()
		elif OS.get_cmdline_user_args().has("feni"):
			# Spektroskopi II: M-tipi adaylar haritada; ilkini sec.
			main.sim.research["kes_spec_feni"] = 1
			main.sim.research["kes_spec_pgm"] = 1
			main.sim._rebuild_effects()
			main._open_map()
			main._on_map_node(main.content.nea_targets()[main.content.c_target_total()].id)
		else:
			if OS.get_cmdline_user_args().has("bilimgemi"):
				# Safak'ta hazir bekleyen arastirma gemisi: gonder dugmeleri.
				var rs := Sim.Ship.new()
				rs.id = 98
				rs.def_id = "research_ship"
				rs.design = main.content.get_variant("research_ship", "mk1").design.duplicate(true)
				rs.at = 0
				rs.state = Sim.ShipState.READY
				main.sim.ships.append(rs)
				if OS.get_cmdline_user_args().has("bekle"):
					# Limani bekleyen gemi istasyonun yakininda gorunur.
					rs.state = Sim.ShipState.DOCKING
				if OS.get_cmdline_user_args().has("hedefte"):
					# Asteroidin yorungesinde arastiran gemi (bos uzay, asteroit).
					rs.at = -1
					var ti := 1
					for a in OS.get_cmdline_user_args():
						if String(a).begins_with("hedef="):
							ti = int(String(a).substr(6))
					rs.target = main.content.nea_targets()[ti].id
					rs.state = Sim.ShipState.WAITING
			main._on_map_node(main.content.nea_targets()[1].id)
			if OS.get_cmdline_user_args().has("bekle"):
				main._close_map()
	if frame == 6 and asteroid:
		main._set_focus(1)
		main.view.dist = 70.0
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("uzak="):
				main.view.dist = float(String(a).substr(5))
			if String(a).begins_with("don="):
				main.view.yaw = float(String(a).substr(4))
			if String(a) == "kazici":
				# Kazicinin alaninin ortasi.
				for f in main.st().footprints():
					main.view.target = Vector3((int(f["x0"]) + int(f["x1"])) * 0.5 * BaseView.CELL, -3.0,
						(int(f["y0"]) + int(f["y1"])) * 0.5 * BaseView.CELL)
		main.view._update_camera()
	# "liman": odaktaki istasyona Gemi Limani kurulur, tanker yanasik
	# ("liman=tasarim": tasarim modunda liman alani gorunur; "liman=alici":
	# alici gemi yukleniyor; "liman=yaklas": alici gemi yanasiyor;
	# "liman=ayril": alici gemi ana motorla ayriliyor; "liman=gemi": oyuncunun
	# tankeri yanasiyor).
	if frame == 7 and _arg_prefix("liman"):
		_port_shot()
	# "borc": kredi hattindan 250.000 kullanilmis, bir gunluk faiz odenmis;
	# ayrintilar acik.
	if frame == 5 and OS.get_cmdline_user_args().has("borc"):
		main.sim.credits = -250000
		main.sim.interest_last = 343
		main.sim.interest_total = 343
		main._toggle_details()
	# "yorunge": itici uyarisi, acik ayrintilar ve kontrol modulunun irtifa
	# dugmeleri. "dusus": yorungeden dusen istasyonun oyun sonu menusu.
	if frame == 5 and OS.get_cmdline_user_args().has("yorunge"):
		main.sim.run_ticks(30)
		main._toggle_details()
		for m in main.sim.modules:
			if main.content.get_module(m.def_id).is_root:
				main._open_inspector(m.id)
	# "kasa": birkac gunluk dolu kosu, borcla; kasa penceresi acik.
	if frame == 5 and OS.get_cmdline_user_args().has("kasa"):
		main.sim.credits -= 400000
		main.sim.run_ticks(Fixed.TICKS_PER_DAY * 2 + 300)
		main._open_info("kasa")
	# "durdu": birkac gun kosup duran moduller penceresini acar.
	if frame == 5 and OS.get_cmdline_user_args().has("durdu"):
		main.sim.run_ticks(Fixed.TICKS_PER_DAY * 2 + 300)
		main._refresh()
		main._open_stalled()
	# "durdu": duran moduller penceresi acik.
	if frame == 40 and OS.get_cmdline_user_args().has("durdu"):
		main._open_stalled()
	# "rafineri": rafineri kurulmus ve metan arastirilmis sayilir (Metan satiri gorunur).
	if frame == 4 and OS.get_cmdline_user_args().has("rafineri"):
		main.sim.research["itk_methane"] = 1
		main.sim.ever_built["refinery"] = true
	# "metan": Metan Unitesi kurulu (oksijen kaynagi yok), bilgi paneli acik.
	if frame == 28 and OS.get_cmdline_user_args().has("metan"):
		main.sim.research["itk_methane"] = 1
		main.sim.ever_built["refinery"] = true
		main.sim.apply_action({ "type": "quick_build", "module": "methane_plant" })
		for m in main.st().modules:
			if m.def_id == "methane_plant":
				m.state = Sim.ModuleState.IDLE
				main._refresh()
				main._open_inspector(m.id)
	# "modul=electrolyzer": o modulun bilgi paneli acik.
	for a in OS.get_cmdline_user_args():
		if frame == 30 and String(a).begins_with("modul="):
			for m in main.st().modules:
				if m.def_id == String(a).substr(6):
					main._open_inspector(m.id)
					break
	# "bilgi=enerji|yorunge|depo": dolu kosuda bilgi penceresi o sekmede.
	for a in OS.get_cmdline_user_args():
		if frame == 5 and String(a).begins_with("bilgi="):
			main.sim.run_ticks(300)
			main._refresh()
			main._open_info(String(a).substr(6))
			for t in OS.get_cmdline_user_args():
				if String(t).begins_with("boy="):
					main._set_info_tier(int(String(t).substr(4)))
	# "kaydir=N": bilgi penceresi N piksel asagi kaydirilir.
	for a in OS.get_cmdline_user_args():
		if frame == 7 and asteroid and String(a).begins_with("bilgi="):
			main._open_info(String(a).substr(6))
		if frame == 8 and String(a).begins_with("kaydir="):
			main._info_scroll.scroll_vertical = int(String(a).substr(7))
	if frame == 5 and OS.get_cmdline_user_args().has("dusus"):
		main.sim.deorbited = true
	if frame == 5 and builds:
		_queue_builds()
	if frame == 5 and OS.get_cmdline_user_args().has("bakim"):
		# Uc modul asinmis: biri yarida, biri verim %50, biri yakinda.
		var n := 0
		for m in main.sim.modules:
			var iv: int = main.sim.maint_interval_of(m.def_id)
			if not m.is_built() or iv <= 0:
				continue
			m.wear = [iv * 2 + 5, iv + 10, iv - 30, iv * 9 / 10][mini(n, 3)]
			n += 1
		main.sim.run_ticks(3)
	# "ekipipucu": insaat penceresinde "Yasam Birimi gerekli" ipucuna dokunulur.
	if frame == 12 and OS.get_cmdline_user_args().has("ekipipucu"):
		for wv in main._work_views:
			if (main._builds as Control).is_ancestor_of(wv["root"]):
				main._set_work_fold(true)
				(wv["chint"] as Button).pressed.emit()
	# "akordeon": is gucu akordeonu acik.
	if frame == 6 and OS.get_cmdline_user_args().has("akordeon"):
		main._set_work_fold(true)
	if frame == 8 and OS.get_cmdline_user_args().has("bakim"):
		main._open_builds()
	if frame == 8 and builds_list:
		# "ilerle": siradaki ilk iki modul insaatta (%45 ve %10), zemin dolgusu gorunur.
		if OS.get_cmdline_user_args().has("ilerle"):
			var bq: Array = main.sim.build_queue()
			for k in mini(bq.size(), 2):
				var bm: Sim.StationModule = bq[k]
				bm.state = Sim.ModuleState.BUILDING
				bm.build_progress = main.content.get_module(bm.def_id).build_work * [45, 10][k] / 100
		main._open_builds()
		main._toggle_builds_total()
		var q: Array = main.sim.build_queue()
		main._toggle_build_row((q[q.size() - 1] as Sim.StationModule).id)
	# "kesif": Spektroskopi I, kadrolu bir gozlemevi ve bulunmus iki aday.
	if frame == 4 and OS.get_cmdline_user_args().has("kesif"):
		var ks: Sim = main.sim
		ks.research["kes_spec_water"] = 1
		for r in range(1, 8):
			var done := false
			for y in range(-r, r + 1):
				for x in range(-r, r + 1):
					if not done and ks.place_error(x, y, "observatory") == Sim.PlaceError.OK:
						ks.apply_action({ "type": "place", "x": x, "y": y, "module": "observatory" })
						ks.apply_action({ "type": "commit" })
						ks.module_at(x, y).state = Sim.ModuleState.IDLE
						ks.module_at(x, y).staff_robots = 3
						done = true
			if done:
				break
		ks.robots_built = ks.robot_slots()
		# "android": bir ARGE cekirdegi, iki arastirmaci ve android robotlar.
		if OS.get_cmdline_user_args().has("android"):
			ks.research["rob_android"] = 1
			ks.crew = 3
			ks.crew_supplied = true
			for r2 in range(1, 8):
				var put := false
				for y in range(-r2, r2 + 1):
					for x in range(-r2, r2 + 1):
						if not put and ks.place_error(x, y, "rd_core") == Sim.PlaceError.OK:
							ks.apply_action({ "type": "place", "x": x, "y": y, "module": "rd_core" })
							ks.apply_action({ "type": "commit" })
							var cm := ks.module_at(x, y)
							cm.state = Sim.ModuleState.IDLE
							cm.staff_crew = 2
							cm.staff_robots = 1
							put = true
				if put:
					break
		for k in 2:
			ks.nea_found.append(ks.next_nea_target())
		ks.nea_search_pts = ks.nea_search_need() * 37 / 100
		if lab:
			_science_world()
		main._sci_tab = science
		main._open_science()
		# "roket=<sn>": Dunya sekmesinin arka planinda kalkis o saniyede.
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("roket="):
				main._sci_ground.launch_backdrop()
				main._sci_ground.t = float(String(a).substr(6))
		if lab and science != "K":
			main._select_sci("kim_electro" if science == "D" else "kim_bubble")
		# "secim=<dugum>": ayrintida bu dugum acik.
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("secim="):
				main._sci_selected = ""
				main._select_sci(String(a).substr(6))
			# "kaydir=<px>": bilim listesi asagi kaydirilir (agac gorunsun).
			if String(a).begins_with("kaydir="):
				var sc := main._sci_body.get_parent().get_parent() as ScrollContainer
				var px := int(String(a).substr(7))
				main.get_tree().create_timer(0.3).timeout.connect(func() -> void: sc.scroll_vertical = px)
	if frame == 6 and science != "" and OS.get_cmdline_user_args().has("secimyok"):
		main._sci_selected = ""
		main._sci_key = ""
		main._refresh_science()
	if frame == 5 and design:
		main._enter_design()
		_draft_some()
	# Menu, palet dugmeleri yerlestikten sonra acilir (konumu onlara gore).
	if frame == 40 and design and menu:
		# "menu=build" gibi bir arguman baska bir grubun menusunu acar.
		var gid := "energy"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("menu="):
				gid = a.substr(5)
		main._open_group_menu(gid)
		# "boy=<n>": menude o boy sekmesi secili.
		for a in OS.get_cmdline_user_args():
			if a.begins_with("boy="):
				main._set_group_tier(gid, int(a.substr(4)))
		# "sirada=<modul>": acacak arastirma sirada; menu turuncu, dokunus penceresi.
		for a in OS.get_cmdline_user_args():
			if a.begins_with("sirada="):
				var mid := a.substr(7)
				var w: Sim = main.sim.world()
				w.ever_built[mid.trim_suffix("_2")] = true
				var nid := w.research_unlock(mid)
				if nid != "" and not w.is_queued(nid):
					(w.research_queue[w.research_stage_of(nid).place] as Array).append(nid)
				main._filter_palette()
				if OS.get_cmdline_user_args().has("dokun"):
					main._pick_module(mid)
	# "parca=<id>" (tersane ile): o parcanin ekrandaki yerine gercek dokunus.
	if frame == 45 and main._sd_slip != 0 and not OS.get_cmdline_user_args().has("yakin"):
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("parca="):
				var pid := String(a).substr(6)
				for i in main._sd_design.size():
					if String(main._sd_design[i]["p"]) == pid:
						var pos: Variant = main.view.part_screen_pos(i)
						if pos != null:
							var picked: int = main.view._pick_in(main.view._slip_ships.get(main._sd_slip, {}), pos)
							print("parca dokunusu: %s -> %d (beklenen %d)" % [pid, picked, i])
							main._on_ship_part_tapped(picked)
						break
	# "yakin" (tersane ile): arayuz gizli, kamera taslak gemiye yakin ve
	# egik ("aci=<derece>" yatay donus, varsayilan 35).
	if frame == 50 and OS.get_cmdline_user_args().has("yakin") and main._sd_slip != 0:
		main._ui.visible = false
		var parts: Array = main._sd_view_parts(main._sd_design)
		var lift: float = ModuleArt.ship_hull(parts, BaseView.ship_accent(parts))["lift"]
		var c: Vector3 = BaseView.zone_origin(main._sd_zone()) + main.view._design_center(parts) + Vector3(0, lift, 0)
		main.view.target = c
		main.view.pitch = 0.62
		main.view.yaw = deg_to_rad(35.0)
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("aci="):
				main.view.yaw = deg_to_rad(float(String(a).substr(4)))
		main.view.dist = 62.0
		main.view._update_camera()
	# "gemiekran": son gemi (liman ile: yanasik tanker) gemi ekraninda;
	# "gemiekran=yol": gemi yolda (bos uzay, kayan toz); "parca=<id>": o
	# parca secili. "baslik": ust kutunun istasyon/gemi listesi acik.
	if frame == 12 and _arg_prefix("gemiekran"):
		var sh: Sim.Ship = main.sim.ships[main.sim.ships.size() - 1]
		if OS.get_cmdline_user_args().has("gemiekran=yol"):
			sh.state = Sim.ShipState.TRANSIT
			sh.berth = 0
			sh.depart_tick = main.sim.tick - 100
			sh.arrive_tick = main.sim.tick + 900
			main._reset_ship_watch()
		main._open_ship(sh.id)
		main._on_speed_selected(2)
		for a in OS.get_cmdline_user_args():
			if String(a).begins_with("parca="):
				var parts: Array = main._sd_view_parts(main.sim.ship_def(sh).design)
				for i in parts.size():
					if String(parts[i]["p"]) == String(a).substr(6):
						main._ship_select_part(i)
						break
	if frame == 45 and OS.get_cmdline_user_args().has("buyukharcama"):
		main._ask_if_heavy("Dev döküm", main.content.get_module("foundry_3").cost, "Yine de kur", func() -> void: pass)
	if frame == 45 and OS.get_cmdline_user_args().has("baslik"):
		main._close_map()
		main._toggle_pick_menu()
	# "hizmenu": sagdaki acilir hiz menusu acik.
	if frame == 45 and OS.get_cmdline_user_args().has("hizmenu"):
		main._pick_speed(3)
		main._toggle_speed_menu()
	# "iscilik[=bakim]": kurulan bir depo (ya da bakim isteyen modul); robotlar
	# ve insanlar ise varmis olsun (animasyon ileri sarilir).
	if frame == 6 and _arg_prefix("iscilik"):
		_work_setup(OS.get_cmdline_user_args().has("iscilik=bakim"))
	if frame == 12 and _arg_prefix("iscilik"):
		for i in 160:
			main.view._workers._process(0.1)
	if frame == 40 and _arg_prefix("iscilik"):
		main.view.look_at_point(_work_look, 38.0)
	# "gemiinsa" (nea ile): kizakta tanker kuruluyor, isciler gemide.
	if _arg_prefix("gemiinsa"):
		if frame == 8:
			main._close_map()
			var slip: Variant = main.sim.module_at(2, 0)
			print("gemiinsa: ", main.sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "tanker" }))
		if frame == 14:
			var sl: Variant = main.sim.module_at(2, 0)
			var job: Dictionary = main._work_job(main.st(), ["build", sl.id])
			main.view.set_work(job, 3, {}, 0, 3)
			for i in 160:
				main.view._workers._process(0.1)
		if frame == 40:
			for k in main.view._slip_ships:
				var box: AABB = main.view._world_box(main.view._slip_ships[k]["root"])
				print("gemiinsa gemi ", k, " ", box)
				main.view.look_at_point(box.get_center(), 70.0)
			for w in main.view._workers._robots:
				print("gemiinsa robot ", w["state"], " ", w["pos"])
	# "astgemi": asteroitte bekleyen gemi Safak odaktayken acilir.
	if frame == 40 and OS.get_cmdline_user_args().has("astgemi"):
		for sh in main.sim.ships:
			if sh.at > 0:
				sh.state = Sim.ShipState.WAITING
				sh.berth = 0
				print("astgemi: ", sh.id, " at ", sh.at)
				main._set_focus(0)
				main._open_ship(sh.id)
				break
	# "yakitdepo": Depo sekmesi, yakit bolumune kaydirilmis.
	if frame == 30 and OS.get_cmdline_user_args().has("yakitdepo"):
		main.sim.run_ticks(5)
		main._open_info("depo")
	if frame == 34 and OS.get_cmdline_user_args().has("yakitdepo"):
		var n: Node = main._fluid_box
		while n != null and not (n is ScrollContainer):
			n = n.get_parent()
		if n != null:
			(n as ScrollContainer).ensure_control_visible(main._fluid_rows["propellant"][4])
	# "gemisec": ekrandaki ilk kimlikli gemiye dokunulur (alttaki gemi paneli).
	if frame == 52 and OS.get_cmdline_user_args().has("gemisec"):
		var v = main.view
		var nodes: Array = []
		for sh in v._traffic._ships:
			nodes.append(sh.node)
		nodes.append_array(v._ships_root.get_children())
		for n in nodes:
			if n.has_meta("info") and not (n.get_meta("info") as Dictionary).is_empty():
				var box: Variant = v._world_box(n)
				if box == null:
					continue
				var sp: Vector2 = v._camera.unproject_position((box as AABB).get_center())
				var got: Dictionary = v.pick_ship(sp)
				print("gemisec: ", n.get_meta("info"), " -> ", got, " @", sp)
				main._open_ship_pick(got)
				break
	# Ilk kareler duzen hesaplanirken ve kamera tepeye donerken gecer.
	if frame < 60:
		return false

	var img := root.get_texture().get_image()
	if img == null:
		print("kare yakalanamadi")
		quit(1)
		return true
	var err := img.save_png(out_path)
	# Telefon butcesi icin kaba olcu: kare basina cizim cagrisi ve ucgen.
	print("cizim cagrisi: %d, ucgen: %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("kaydedildi: %s (%dx%d, hata=%d)" % [out_path, img.get_width(), img.get_height(), err])
	quit(0)
	return true


## Gosterim icin: bos bir hucreye panel ekle, bir uc modulu sok.
func _draft_some() -> void:
	var cells: Array = main._valid_cells()
	if not cells.is_empty():
		main._on_cell_tapped(cells[0])
	main._set_tool("radiator")
	cells = main._valid_cells()
	if not cells.is_empty():
		main._on_cell_tapped(cells[cells.size() - 1])
	main._set_tool("remove")
	for m in main.sim.modules:
		var d = main._draft.get_module(m.id)
		if d != null and main._draft.can_remove(m.id) and m.def_id != "control" and m.def_id != "docking":
			main._on_cell_tapped(Vector2i(m.x, m.y))
			break
	main._set_tool("solar")


## Kizak -> cekirdek gemisi -> ilk adayda istasyon -> tanker yolda.
func _nea_world() -> void:
	main.sim.asteroids_found = true
	var sim: Sim = main.sim
	for a in [{ "type": "buy_license", "license": "shipbuilding" },
			{ "type": "place", "x": 1, "y": 0, "module": "truss" },
			{ "type": "place", "x": 2, "y": 0, "module": "slipway" }, { "type": "commit" }]:
		sim.apply_action(a)
	# Gemiler yalniz Gemi Limani'na yanasir: Safak'ta kurulu bir liman.
	if not OS.get_cmdline_user_args().has("limansiz"):
		sim._spawn_built("ship_port", 0, 1)
		sim._recalc_station()
	if OS.get_cmdline_user_args().has("pil"):
		sim._spawn_built("battery", -2, 0)
		sim._recalc_station()
		sim.battery_charge = sim.battery_capacity * 63 / 100

	# Kurulum is ister (docs/12): is gemisi Dunya'dan gelir (arac kisayolu).
	sim.spawn_ship_from_earth("work_ship")
	var worker: Sim.Ship = sim.ships[0]
	var fill_until := func(cond: Callable) -> void:
		var guard := 0
		while not cond.call() and guard < 20000:
			for rid in ["struct", "mech", "elec"]:
				sim.store[rid] = sim.capacity_of(rid)
			sim.step()
			guard += 1
	var slip := sim.module_at(2, 0)
	fill_until.call(func() -> bool: return slip.is_built())
	sim.research["kes_spec_water"] = 1    # cekirdek gemisi Spektroskopi I ister
	sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "core_ship" })
	var core: Sim.Ship = sim.ships[sim.ships.size() - 1]
	fill_until.call(func() -> bool: return core.state == Sim.ShipState.READY)
	var t: ContentDb.NeaTarget = main.content.nea_targets()[0]
	sim.apply_action({ "type": "launch", "ship": core.id, "target": t.id,
		"deliver": { "struct": 30, "mech": 16, "elec": 8 }, "fast": true })
	core.fuel = main.content.get_ship("core_ship").fuel_capacity
	while sim.outposts.is_empty():
		sim.step()
	var o: Sim = sim.outposts[0]
	# Rafineri bir kazici kurulunca acilir (docs/13).
	# (1,0) Kontrol, (-1,0) Genel Ambar, (0,-1) Gemi Limani: kolun yerlesimi.
	for a in [{ "type": "place", "station": 1, "x": 0, "y": 1, "module": "regolith_digger" },
			{ "type": "commit", "station": 1 },
			{ "type": "quick_build", "station": 1, "module": "regolith_silo" }]:
		sim.apply_action(a)
	var dig := o.module_at(0, 1)
	var guard := 0
	while not dig.is_built() and guard < 20000:
		for rid in ["struct", "mech", "elec"]:
			o.store[rid] = o.capacity_of(rid)
		sim.step()
		guard += 1
	sim.apply_action({ "type": "quick_build", "station": 1, "module": "refinery" })
	for rid in ["struct", "mech", "elec"]:
		o.store[rid] = o.capacity_of(rid)
	sim.apply_action({ "type": "build_ship", "at": 0, "slipway": slip.id, "ship": "tanker" })
	var tk: Sim.Ship = sim.ships[sim.ships.size() - 1]
	fill_until.call(func() -> bool: return tk.state == Sim.ShipState.READY)
	# Is gemisi asteroide gider, oradaki modulleri kurar.
	sim.apply_action({ "type": "set_route", "ship": worker.id, "route": 1,
		"deliver": {}, "bring": [], "fast": true })
	sim.apply_action({ "type": "set_route", "ship": tk.id, "route": 1,
		"deliver": { "struct": 10 }, "bring": ["water", "carbon"], "fast": true })
	tk.fuel = main.content.get_ship("tanker").fuel_capacity
	for _i in 300:
		sim.step()
	main._refresh()


## "lojistik": sinirlar (asteroitte su ve regoliti Safak'a gonder, Safak'ta
## su varsayilan, islenmis malzeme %50 ustu satilir), tanker otomatik.
func _logistics_shot() -> void:
	var sim: Sim = main.sim
	sim.apply_action({ "type": "set_limit", "shared": true, "key": "water", "min": 0, "max": 0 })
	sim.apply_action({ "type": "auto_water", "on": true })
	sim.apply_action({ "type": "set_limit", "shared": true, "key": "raw", "min": 0, "max": 20 })
	var tk: Sim.Ship = sim.ships[sim.ships.size() - 1]
	sim.apply_action({ "type": "auto_haul", "ship": tk.id, "on": true })
	sim._spawn_built("carbon_silo", 12, 12)
	sim._spawn_built("metal_silo", 14, 12)
	sim._recalc_station()
	sim.store["carbon"] = 180000
	sim.store["metal"] = 40000
	sim.apply_action({ "type": "set_limit", "key": "made", "min": 0, "max": 50 })
	sim.buyer_last = { "tick": sim.tick, "credits": 4200, "items": { "carbon": 150000 } }
	sim.step()
	main._refresh()
	main._open_logistics()


## Bilim ekrani icin: enstitu, kuyruk, ARGE cekirdegi ve proses unitesi.
func _science_world() -> void:
	var sim: Sim = main.sim
	sim.credits = 2000000
	sim.apply_action({ "type": "found_institute" })
	for nid in ["mal_simulant", "kim_electro", "enj_battery", "kes_survey"]:
		sim.apply_action({ "type": "queue_research", "node": nid })
	sim.research["mal_simulant"] = 1
	sim.research_queue["D"].erase("mal_simulant")
	for p in [[0, 1, "rd_core"], [0, 2, "lab_process"]]:
		if sim.place_error(p[0], p[1], p[2]) == Sim.PlaceError.OK:
			sim.apply_action({ "type": "place", "x": p[0], "y": p[1], "module": p[2] })
	sim.apply_action({ "type": "commit" })
	for m in sim.modules:
		m.state = Sim.ModuleState.IDLE
		if m.def_id == "rd_core":
			m.staff_crew = 2
	sim.crew = 3                 # iki arastirmaci tahsisli, biri insaatta
	sim.crew_supplied = true
	sim.research["kim_electro"] = 1
	sim._effects_valid = false
	for nid in ["kim_bubble", "mal_vacweld"]:
		sim.apply_action({ "type": "queue_research", "node": nid })
	# Kart zemini dolgusu: biri %40, biri %75 ilerlemis.
	sim.research_progress["enj_battery"] = sim.research_cost("enj_battery") * 2 / 5
	sim.research_progress["kes_survey"] = sim.research_cost("kes_survey") * 3 / 4
	# Eski kayittan kalan, simdi puan alamayan dugum: sirada kirmizi gorunur.
	sim.research_queue["Y"].append("kes_range")
	# Ilk adaydaki anomaliyi cozen bir arastirma gemisi; ikinci anomali cozulmus.
	var sh := Sim.Ship.new()
	sh.id = 99
	sh.def_id = "research_ship"
	sh.design = main.content.get_variant("research_ship", "mk1").design.duplicate(true)
	sh.target = main.content.nea_targets()[0].id
	sh.at = -1
	sh.state = Sim.ShipState.WAITING
	sim.ships.append(sh)
	sim.anomalies_solved["an_density"] = true
	sim.run_ticks(60 * 5)


## Uc modul insaat sirasinda: biri kuruluyor, ikisi malzeme bekliyor.
func _queue_builds() -> void:
	var sim: Sim = main.sim
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = 0
	sim.store["struct"] = 8
	for def_id in ["truss", "truss", "radiator", "battery", "warehouse"]:
		var placed := false
		for r in range(1, 5):
			for y in range(-r, r + 1):
				for x in range(-r, r + 1):
					if not placed and sim.apply_action({ "type": "place", "x": x, "y": y, "module": def_id }):
						placed = true
	sim.apply_action({ "type": "commit" })
	sim.run_ticks(200)
	print("insaat sirasi: ", sim.build_queue().size())


var _work_look := Vector3.ZERO


func _work_setup(maint: bool) -> void:
	var sim: Sim = main.sim
	if maint:
		var m: Sim.StationModule = null
		for x in sim.modules:
			if sim.maint_interval_of(x.def_id) > 0 and x.def_id != "control":
				m = x
		m.wear = sim.maint_interval_of(m.def_id) * 2
		_work_look = BaseView.cell_to_world(Vector2i(m.x, m.y))
		return
	for rid in ["struct", "mech", "elec"]:
		sim.store[rid] = sim.capacity_of(rid)
	var spot := sim.quick_spot("warehouse")
	sim.apply_action({ "type": "quick_build", "module": "warehouse" })
	for i in 4:
		sim.step()
	var at: Vector2i = spot.get("at", Vector2i.ZERO)
	var m := sim.module_at(at.x, at.y)
	print("iscilik: ", spot, " ", sim.work_now(), " ", m.build_progress if m != null else -1)
	_work_look = BaseView.cell_to_world(at)


func _arg_prefix(prefix: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with(prefix):
			return true
	return false


func _port_shot() -> void:
	var sim: Sim = main.sim
	var here: Sim = main.st()
	sim.licenses["shipbuilding"] = true
	var spot := Vector2i(999, 999)
	for r in range(1, 6):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				if spot.x == 999 and here.place_error(x, y, "ship_port") == Sim.PlaceError.OK:
					spot = Vector2i(x, y)
	if spot.x == 999:
		push_error("liman yeri yok: %d" % here.place_error(1, 1, "ship_port"))
		return
	here.apply_action({ "type": "place", "x": spot.x, "y": spot.y, "module": "ship_port" })
	here.apply_action({ "type": "commit" })
	var port := here.module_at(spot.x, spot.y)
	port.state = Sim.ModuleState.IDLE
	var args := OS.get_cmdline_user_args()
	if args.has("liman=ayril"):
		# Alici gemi satistan sonra ayriliyor: ana motor yaniyor.
		here.buyer_last = { "tick": here.tick - main.content.scenario.dock_ticks * 65 / 100,
			"credits": 1, "items": {}, "port": port.id }
	elif args.has("liman=alici") or args.has("liman=yaklas"):
		# Alici gemi (docs/11 §4.1): yukleniyor ya da yanasmanin %70'inde (RCS).
		here.buyer_port = port.id
		if args.has("liman=yaklas"):
			here.buyer_state = Sim.BuyerState.DOCKING
			here.buyer_tick = here.tick + main.content.scenario.dock_ticks * 3 / 10
		else:
			here.buyer_state = Sim.BuyerState.LOADING
			here.buyer_tick = here.tick + main.content.scenario.buyer.load_ticks
	else:
		var sh := sim.spawn_ship_from_earth("tanker")
		sh.at = here.station_id
		sh.state = Sim.ShipState.BERTHED
		sh.phase = Sim.ShipPhase.READY
		sh.berth = port.id
		# "liman=gemi": tanker yanasmanin %70'inde; yoksa zaten kenetli.
		if args.has("liman=gemi"):
			main._sync_slip_ships()
			main._port_watch[port.id]["start"] = float(here.tick) - main.content.scenario.dock_ticks * 0.7
		else:
			main._reset_ship_watch()
	main._sync_view(true)
	if OS.get_cmdline_user_args().has("liman=tasarim"):
		main._enter_design()
	else:
		main.view.target = BaseView.cell_to_world(spot) + (Vector3(0, -20, 30) if args.has("liman=ayril") or args.has("liman=yaklas") or args.has("liman=gemi") else Vector3.ZERO)
		main.view.dist = 120.0
		main.view._update_camera()
