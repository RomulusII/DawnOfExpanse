class_name BaseView
extends Node3D
## [3] Yorunge ussunun 3D gorunumu: Dunya, isik, kamera, moduller, baglantilar.
##
## Bu dugum simulasyonu BILMEZ. Kendisine verilen yerlesim listesini cizer ve
## oyuncunun dokundugu hucreyi `cell_tapped` ile bildirir. Neyin nereye
## takilabilecegine karar veren tek yer core/sim.gd'dir; burasi yalnizca gosterir.
##
## Kararlar (proje, 2026-11-30 / 12-02):
## - Us tek duzlemde, 2D izgarada yayilir; kat yok.
## - Yan yana iki basincli modul kendiliginden tunelle, digerleri kafesle baglanir.
## - Kamera ussun guneyinde, asagi egik, kuzeye bakar. Kaydirma + dondurme var;
##   dondurulen aci KORUNUR, pusulaya dokununca yeniden kuzeye bakar.
## - Tasarim modunda kamera 90 derece tepeye gecer.

signal cell_tapped(cell: Vector2i)
## Dokunulan zemin noktasi (gemi tasariminda yarim hucre icin).
signal ground_tapped(point: Vector3)
signal camera_turned(yaw: float)
## Gemi ekraninda dokunulan parca: tasarim listesindeki sirasi (-1 = bos yer).
signal ship_part_tapped(index: int)
## Ekrandaki baska bir gemiye dokunuldu: main'in verdigi kimlik sozlugu.
signal ship_tapped(info: Dictionary)

const CELL := ModuleArt.CELL
## Titreme genligi (dunya birimi; hucre 10): esikte hafif, dususte sert.
const SHAKE_MIN := 0.03
const SHAKE_MAX := 0.45
## Genlik basina donme (radyan / birim).
const SHAKE_TILT := 0.012
const SUN_DIR := ModuleArt.SUN_DIR

const PITCH_VIEW := 0.68
const PITCH_TOP := 1.565
const DIST_MIN := 22.0
const DIST_MAX := 260.0
const TAP_SLOP := 14.0          ## piksel: bundan az kayan dokunus "tik" sayilir

## MOVE: yeniden duzenleme taslaginda yeni yerine kaymis modul (sari).
enum Look { OK, ADD, REMOVE, BUILD, MOVE }

var _shake := 0.0
var _shake_t := 0.0
var design := false
## Ustte acik pencere varsa true doner: sahne kaydirma/zoom/dokunus almaz
## (pencerede kaydirma listenin sonunda sahneye tasmasin).
var input_blocked: Callable
## Ekran noktasi bir arayuz ogesinin (dugme, kutu) ustunde mi? Oradan baslayan
## dokunus sahneye dokunus sayilmaz (dugmeye basmak secimi kaldirmasin).
var ui_at: Callable
var _press_on_ui := false
var top_down := false                ## gemi tasarimi: tasarim izgarasi olmadan tepeden bakis
var yaw := 0.0
var pitch := PITCH_VIEW
var dist := 95.0
var target := Vector3.ZERO

var _camera: Camera3D
var _sun: DirectionalLight3D
var _earthshine: DirectionalLight3D
var _env: Environment
var _sky_mat: ShaderMaterial
var _earth_mat: ShaderMaterial
var _backdrop: MeshInstance3D
var _rock: MeshInstance3D               ## asteroit yuzeyi (yalnizca asteroit istasyonunda)
var _site := "leo"
var _site_km := 0.0                ## guc ussunde Dunya'nin uzakligi (km)
var _modules_root: Node3D
var _links_root: Node3D
var _grid: MeshInstance3D
var _valid: MultiMeshInstance3D
var _hover: MeshInstance3D
var _marks_root: Node3D
var _zones_root: Node3D
var _zones: Array = []               ## Sim.build_zones() sozlukleri
## Kaziyicilarin hareketli parcalari: { cart, wheels, bucket, arms, lamps, phase }.
var _dig_fx: Array = []
const WorkCrew := preload("res://game/base3d/work_crew.gd")
var _workers: Node3D                  ## WorkCrew: robotlar ve giysili insanlar (yalniz gorsel)
var _build_mats: Dictionary = {}      ## insaattaki modul id -> kendi yari saydam malzemesi
var _robot_total := 0
var _ships_root: Node3D              ## kizaklardaki gemiler (docs/11 §2.4)
var _port_ships: Dictionary = {}     ## liman hucresi -> { root, base, out, flames, puffs } (set_port_ship_motion)
var _ship_grid: MeshInstance3D       ## gemi tasariminda yarim hucre izgarasi
var _traffic: ShipTraffic

var _ghost_mats: Dictionary = {}
var _cell_mats: Dictionary = {}
var _pressurized: Dictionary = {}    ## def_id -> bool
## (def_a, def_b) -> bool: iki tip birbirine baglanir mi? Yan yana ama
## baglanmayan ciftlerin arasina tunel ya da kafes cizilmez.
var _linkable: Callable = Callable()
var _bounds := Rect2i(0, 0, 1, 1)

var _daylight := 1.0
var _daylight_goal := 1.0
var _spin := 0.0
## Animasyon saati (sn): oyun hizina gore ilerler, duraklatinca durur. Kazici,
## gemi iticileri, kapaklar ve isciler buna bakar.
var anim_clock := 0.0
## Yer izi kaymasi, gercek yorunge hizinin bu kesri (yalniz gorsel).
const TRACK_SPEED := 0.1
## Time-lapse (akis rejimi, docs: oyun hizi): gece-gunduz yanip sonmez,
## yorunge ortalamasi isikta durur; Dunya yer izi sakin bir hizla kayar.
var _timelapse := false
var _timelapse_light := 1.0
var _sunlit_now := true
var _track := -1.0                    ## yer izi konumu (tick)
var _sky_tick := -1.0                 ## gok icin ham tick (kesirli)
var _sky_ang := SKY_A0                ## gunesin yorunge duzlemindeki acisi (0 = tepe)
var _sun_eph := Vector3.RIGHT          ## Gunes'in ve Ay'in yonu, harita sahnesinde (Ephem)
var _moon_eph := Vector3.ZERO         ## ZERO: bilinmiyor
## Gunesi izleyen panel kanatlari: [MeshInstance3D, mafsalin dunya donusumu].
var _solar_wings: Array = []
var _wing_sun := Vector3.ZERO         ## kanatlarin en son dondugu gunes yonu
var _track_last := -1.0
var _sky_daylight := 1.0

## Girdi durumu
var _touches: Dictionary = {}        ## parmak indeksi -> konum
var _press_pos := Vector2.ZERO
var _moved := false
var _grab: Variant = null            ## surukleme baslangicindaki zemin noktasi
var _rotating := false
var _pinch: Dictionary = {}
var _last_drag := Vector2.ZERO

# Gemi ekrani: kamera bir gemiye kilitlenir (hedef her kare geminin ortasi);
# surukleme gemiye bakis acisini degistirir, kaydirma yoktur. Gemi limanda ya
# da kizaktaysa istasyon gorunur; yoldaysa / yorungede tek basina, bos uzayda.
const SHIP_DIST_MIN := 7.0
const SHIP_DIST_MAX := 240.0
const SHIP_PITCH_MAX := 1.45
const DUST_COUNT := 320
const DUST_SPEED := 46.0             ## en yakin tozun kayma hizi (m/sn, oyun hizi 1x)
const DUST_LENGTH := 140.0           ## toz bulutunun gemi ekseni boyunca yari boyu (m)
const DUST_RADIUS := 75.0            ## toz bulutunun yaricapi (m)
var ship_mode := false
var _follow: Dictionary = {}         ## { root, o, design } — kamerasi kilitli gemi
var _station_cam: Dictionary = {}    ## gemi ekranina girmeden onceki kamera
var _space_root: Node3D              ## bos uzaydaki gemi + toz
var _space_ship: Node3D
var _space_key := ""
var _space_ship_id := -1              ## bos uzayda gosterilen gemi (degisince kapak aninda)
## Hedefte suren is: "deck" (bilim guvertesi olcuyor), "lander" (inis araci
## yuzeyde) ya da "". _work_t: isin gercek zamanli saati (duraklatinca durur).
var _space_work := ""
var _work_t := 0.0
var _work_since := 0.0                ## isin basladigi oyun ani (tick): inis araci dongusu ondan sayilir
## Arastirilan asteroit (bos uzayda, gemi hedefteyken): hedef id -> mesh onbellegi.
var _space_rock: MeshInstance3D
var _rock_key := ""
var _rock_meshes: Dictionary = {}
var _space_hinges: Array = []
var _space_hatch := 0.0
var _space_hatch_goal := 0.0
var _dust: MultiMeshInstance3D
var _dust_pts: PackedVector3Array = PackedVector3Array()
var _dust_near: PackedFloat32Array = PackedFloat32Array()
var _dust_on := false
## Geri cagrilan geminin donus manevrasi (bos uzay): gecen sure (sn, oyun
## hizina bagli; < 0 = yok), tozun yonu/hizi (1 = burun yonunde gidiyor),
## motor alevleri ve RCS.
var _turn_t := -1.0
var _dust_v := 1.0
var _space_fx: Dictionary = {}
var _highlight: MeshInstance3D
var _highlight_part := -1
## Tersane (docs/11 §2.4): bu kizaktaki gemi parcalari dokunulabilir (0 = yok).
var pick_slip := 0
var _slip_ships: Dictionary = {}     ## kizak modul id -> { root, o, design }
## Limani bekleyen ya da uzaktan gelen gemiler: sira -> { root, hold, nose }
## (set_hold_ship_motion). Bekleme yeri limanin yanasma baslangicidir: liman
## bosalinca yanasma ayni yerden surer.
var _hold_ships: Dictionary = {}
## Gemi ekraninda arayuzun bos biraktigi dikey bant: gemi onun ortasinda
## gorunur (kamera v_offset ile kayar). dy: bant ortasinin ekran ortasindan
## farki (yari yukseklik orani, - yukari); frac: bandin ekrana orani.
var _frame_dy := 0.0
var _frame_frac := 1.0


func setup(pressurized_by_def: Dictionary, linkable: Callable = Callable()) -> void:
	_pressurized = pressurized_by_def
	_linkable = linkable


func _ready() -> void:
	_build_world()
	_update_camera()


# ----------------------------------------------------------------- dunya ---

func _build_world() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color.BLACK
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://game/base3d/env_sky.gdshader")
	_sky_mat.set_shader_parameter("sun_dir", SUN_DIR.normalized())
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.55
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.0
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.965, 0.91)
	_sun.light_energy = 2.2
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 220.0
	_sun.shadow_bias = 0.04
	_sun.shadow_normal_bias = 1.2
	add_child(_sun)
	_sun.basis = Basis.looking_at(-SUN_DIR.normalized(), Vector3.UP)

	# Dunya'dan yansiyan isik: alttan, mavimsi, golgesiz.
	_earthshine = DirectionalLight3D.new()
	_earthshine.light_color = Color(0.45, 0.62, 1.0)
	_earthshine.light_energy = 0.35
	_earthshine.shadow_enabled = false
	add_child(_earthshine)
	_earthshine.basis = Basis.looking_at(Vector3(0.1, 1.0, 0.2).normalized(), Vector3.FORWARD)

	_camera = Camera3D.new()
	_camera.near = 0.5
	_camera.far = 3000.0
	_camera.fov = 50.0
	add_child(_camera)
	_camera.make_current()

	_earth_mat = ShaderMaterial.new()
	_earth_mat.shader = load("res://game/base3d/earth_backdrop.gdshader")
	_earth_mat.set_shader_parameter("day_tex", _space_tex("earth_day"))
	_earth_mat.set_shader_parameter("star_tex", _space_tex("stars"))
	var detail := _noise_tex(7, 6.0, 5)
	detail.width = 256
	detail.height = 256
	_earth_mat.set_shader_parameter("detail_tex", detail)
	# Katmanlar ilk set_low_gfx'te yuklenir (dusuk grafikli cihaz hic yuklemez).
	_earth_mat.set_shader_parameter("use_layers", false)
	_earth_mat.set_shader_parameter("sun_dir", SUN_DIR.normalized())
	_backdrop = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_backdrop.mesh = quad
	_backdrop.material_override = _earth_mat
	_backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_backdrop.extra_cull_margin = 16384.0
	_camera.add_child(_backdrop)

	# Asteroit yuzeyi: ussun altinda koyu, kraterli bir zemin. Dunya levhasi
	# yerine gorunur (set_site).
	_rock = MeshInstance3D.new()
	var ground := PlaneMesh.new()
	ground.size = Vector2(900, 900)
	_rock.mesh = ground
	# Gurultu dokusu ilk asteroit ziyaretinde uretilir (_show_rock): web'de
	# uretim ana is parcaciginda, eski telefonda acilisa ~0.8 sn ekliyordu.
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.2, 0.18, 0.16)
	rock_mat.uv1_scale = Vector3(6, 6, 6)
	rock_mat.roughness = 0.95
	_rock.material_override = rock_mat
	_rock.position = Vector3(0, -7.0, 0)
	_rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rock.visible = false
	add_child(_rock)

	_modules_root = Node3D.new()
	add_child(_modules_root)
	_links_root = Node3D.new()
	add_child(_links_root)
	_marks_root = Node3D.new()
	add_child(_marks_root)
	_zones_root = Node3D.new()
	_zones_root.name = "InsaatBolgeleri"
	add_child(_zones_root)
	_ships_root = Node3D.new()
	_ships_root.name = "KizakGemileri"
	add_child(_ships_root)
	_workers = WorkCrew.new()
	_workers.name = "Isciler"
	add_child(_workers)
	_ship_grid = MeshInstance3D.new()
	_ship_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ship_grid.visible = false
	add_child(_ship_grid)
	_traffic = ShipTraffic.new()
	_traffic.name = "GemiTrafigi"
	add_child(_traffic)
	_build_space()

	_grid = MeshInstance3D.new()
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid.visible = false
	add_child(_grid)

	var cell_quad := PlaneMesh.new()
	cell_quad.size = Vector2(CELL * 0.92, CELL * 0.92)
	_valid = MultiMeshInstance3D.new()
	_valid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cell_quad
	_valid.multimesh = mm
	_valid.material_override = _flat_mat(Color(0.34, 0.89, 0.6, 0.12))
	add_child(_valid)

	_hover = MeshInstance3D.new()
	_hover.mesh = cell_quad
	_hover.material_override = _flat_mat(Color(0.34, 0.89, 0.6, 0.35))
	_hover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hover.visible = false
	add_child(_hover)

	_ghost_mats[Look.ADD] = ModuleArt.ghost_material(Color(0.25, 0.85, 0.45, 0.5), Color(0.1, 0.42, 0.2))
	_ghost_mats[Look.REMOVE] = ModuleArt.ghost_material(Color(1.0, 0.4, 0.38, 0.5), Color(0.45, 0.08, 0.07))
	_ghost_mats[Look.BUILD] = ModuleArt.ghost_material(Color(0.62, 0.78, 1.0, 0.33), Color(0.08, 0.14, 0.25))
	_cell_mats[Look.ADD] = _flat_mat(Color(0.34, 0.89, 0.6, 0.22))
	_cell_mats[Look.REMOVE] = _flat_mat(Color(1.0, 0.42, 0.35, 0.22))
	_cell_mats[Look.BUILD] = _flat_mat(Color(0.55, 0.72, 1.0, 0.14))
	_ghost_mats[Look.MOVE] = ModuleArt.ghost_material(Color(1.0, 0.84, 0.25, 0.62), Color(0.5, 0.38, 0.05))
	_cell_mats[Look.MOVE] = _flat_mat(Color(1.0, 0.84, 0.25, 0.2))


## Onceden uretilen, kenarlari dikissiz gurultu dokusu (kara / bulut icin).
func _noise_tex(seed_value: int, freq: float, octaves: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq / 512.0
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = 1024
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	return t


func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.disable_receive_shadows = true
	return m


# ------------------------------------------------------------- yerlesim ---

## Yerlesimi bastan cizer. entries: [{ "def": String, "x": int, "y": int, "look": Look }]
## Istege bagli: "yaw" (modulun dikey eksende donusu, radyan) ve "port": true +
## "id" (gemi yanasabilen dok) + "slots" ([0 ust, 1 alt] agizlari) + "port_face"
## (agzin modul eksenine dikey uzakligi).
## station: birlesik ag istasyon basina saklanir (gemi izlerken odak surekli degisir).
## Agler onbellekte oldugu icin bu ucuzdur: yalnizca MeshInstance3D yaratir.
func show_layout(entries: Array, station := 0, key := "") -> void:
	_use_station(station)
	_stash_key = key
	if design and key == "" and _add_to_layout(entries):
		return
	layout_builds += 1
	if design:
		_release_held()                  # tasarimda taslak hemen gorunmeli
	elif _held.is_empty():
		# Simdilik tut; ayri cizilecek parca azsa asagida hemen birakilir.
		if _merged_node != null and is_instance_valid(_merged_node):
			_hold_layout()
	elif Time.get_ticks_msec() - _held_at > HOLD_MAX_MS:
		_release_held()
	for c in _modules_root.get_children():
		c.queue_free()
	_solar_wings.clear()
	_wing_sun = Vector3.ZERO
	for c in _links_root.get_children():
		c.queue_free()
	for c in _marks_root.get_children():
		c.queue_free()

	_shown = {}
	_shown_at = {}
	_shown_spurs = {}
	_shown_box = Rect2i()
	_shown_any = false
	var keyed := true
	# Kalici (OK) parcalar tek bir aga, malzeme basina tek yuzeye birlestirilir:
	# 25 modullu us ~15 cizim cagrisi olur, ~200 degil. Yerlesim seyrek degistigi
	# icin bu birlestirme yalnizca degisiklikte yapilir.
	var solid: Array = []
	var ports: Dictionary = {}
	_dig_fx.clear()
	_build_mats.clear()
	var robot_homes: Array = []
	var crew_homes: Array = []
	var fallback: Array = []
	for e in entries:
		var cell := Vector2i(int(e["x"]), int(e["y"]))
		var turn := Basis(Vector3.UP, float(e.get("yaw", 0.0)))
		_shown_at[cell] = e
		for c in e.get("cells", []):
			_shown_at[c] = e
		if e.has("id"):
			_shown[int(e["id"]) * 8 + int(e["look"])] = e
		else:
			keyed = false
		_grow_box(e, cell)
		var art := String(e.get("art", e["def"]))
		var mesh := ModuleArt.mesh_for(art)
		art = art.trim_suffix("@big")
		var look: int = e["look"]
		var mxf := _module_xf(e, cell, turn)
		if e.get("anim", "") == "regolith_digger" and look == Look.OK:
			_add_digger_fx(mxf, int(e["id"]))
		# Insaattaki ya da taslaktaki dok henuz gemi alamaz; sokulecek olan alir.
		if e.get("port", false) and (look == Look.OK or look == Look.REMOVE or look == Look.MOVE):
			ports[int(e["id"])] = {
				"xf": Transform3D(turn, cell_to_world(cell)),
				"slots": e.get("slots", [0, 1]),
				"face": float(e.get("port_face", ModuleArt.DOCK_FACE)),
			}
		if look == Look.OK:
			var at_xf := mxf
			if art == "solar":
				# Kanatlar ayri parca: her karede gunese doner (_turn_wings).
				mesh = ModuleArt.mesh_for(String(e.get("art", e["def"])) + "@mast")
				var wing := MeshInstance3D.new()
				wing.mesh = ModuleArt.mesh_for("solar_wing")
				var pxf := mxf * Transform3D(Basis(), ModuleArt.SOLAR_PIVOT)
				wing.transform = pxf
				_modules_root.add_child(wing)
				_solar_wings.append([wing, pxf])
			match art:
				"robot_station":
					for pad in ModuleArt.ROBOT_PADS:
						robot_homes.append(at_xf * pad)
				"habitat":
					crew_homes.append(at_xf * Vector3(0, ModuleArt.AXIS + 2.3, 0))
				"control", "outpost_control", "belt_core":
					fallback.append(at_xf * Vector3(0, ModuleArt.AXIS + 2.6, 0))
			solid.append([mesh, at_xf])
			continue
		_add_ghost(e, cell, mesh, mxf, look)
	_set_bounds()
	# Robot istasyonu yoksa robotlar kontrol modulunun ustunde bekler; yasam
	# modulu yoksa insanlar kontrol modulunden cikar.
	if robot_homes.is_empty():
		for f: Vector3 in fallback:
			robot_homes.append(f + Vector3(-1.4, 0, 0))
			robot_homes.append(f + Vector3(1.4, 0, 0))
	if crew_homes.is_empty():
		crew_homes = fallback
	_homes = [robot_homes, crew_homes]
	_workers.set_homes(robot_homes, crew_homes, _robot_total)

	# Baglantilar: her komsu cift icin bir kez (dogu ve guney komsusu). Cok
	# hucreli modulun kendi hucreleri arasinda baglanti yoktur; ona gelen tunel
	# kenar hucresinin hizasindan girer ve modelin eksenine doner (dirsek).
	var want := {}
	for cell: Vector2i in _shown_at.keys():
		for step: Vector2i in LINK_STEPS:
			_link_pair(solid, cell, step, want)
	_add_spurs(solid, want)
	_batch_flush()
	# Birlesik ag yalniz kalici parcalar degisince yeniden kurulur: tasarimda
	# arac secmek ya da taslak modul koymak onu degistirmez. Degisince (insaat
	# bitti, modul sokuldu) birlestirme birkac kareye bolunur; o arada eski ag
	# ve yeni parcalar ayri ayri cizilir. Eski telefonda tek karede birlestirme
	# oyunu 1-2 sn donduruyordu.
	var keys: Array[String] = []
	for p in solid:
		keys.append("%d:%s" % [(p[0] as Object).get_instance_id(), str(p[1])])
	var mkey := "|".join(keys)
	_merged_node = null
	_loose_nodes = []
	if _merged_mesh == null and defer_merge:
		# Acilista (ana menunun arkasinda) ilk birlestirme de karelere bolunur.
		_merged_key = ""
		_merged_parts = {}
	elif _merged_mesh == null:
		_merged_key = mkey
		_merged_parts = _part_set(keys)
		_merged_mesh = _merge(solid)
		_merge_job = {}
	if mkey == _merged_key:
		_merge_job = {}
		_show_merged()
	else:
		# Eski ag yeni yerlesimin alt kumesiyse (yalniz ekleme) o cizilir,
		# eklenenler ayri; parca kalktiysa hepsi ayri cizilir.
		var additive := true
		var now := _part_set(keys)
		for k in _merged_parts.keys():
			if int(now.get(k, 0)) < int(_merged_parts[k]):
				additive = false
				break
		var left := _merged_parts.duplicate() if additive else {}
		if additive:
			_show_merged()
		var loose: Array[int] = []       # eski agda olmayan parcalar
		for i in solid.size():
			var n := int(left.get(keys[i], 0))
			if n > 0:
				left[keys[i]] = n - 1
			else:
				loose.append(i)
		# Sessiz yenileme yalniz ayri cizilecek parca cokken surer (sokumde
		# hepsi; tasarim onizlemesinin agi yalniz yerinde duran modulleri
		# tasir, yeniden duzenleme kabulunde kayanlarin hepsi "yeni" parcadir).
		# O zaman hicbiri ayri cizilmez, eski sahne ekranda kalir.
		if loose.size() < loose_many:
			_release_held()
		for i in (loose if _held.is_empty() else []):
			var mi := MeshInstance3D.new()
			mi.mesh = solid[i][0]
			mi.transform = solid[i][1]
			_modules_root.add_child(mi)
			_loose_nodes.append(mi)
		if _merge_job.get("key", "") != mkey:
			_merge_job = { "key": mkey, "parts": solid, "set": now, "i": 0, "tools": {}, "order": [] }
	if _merge_job.is_empty():
		_release_held()                  # kalici parcalar degismemis: bekleyecek is yok
	_rebuild_grid()
	_layout_ports = ports
	_traffic.set_ports(ports)
	_shown_ok = design and key == "" and keyed and _shown.size() == entries.size()


## Ekrandaki yerlesimin girdileri. Tasarimda taslaga modul eklendiginde sahne
## bastan kurulmaz, yalniz eklenenler cizilir (_add_to_layout); bunun icin son
## cizilen girdiler burada durur.
var _shown_ok := false               ## asagidakiler ekrandaki tasarim yerlesimini anlatiyor mu
var _shown: Dictionary = {}          ## modul id * 8 + gorunus -> girdi
var _shown_at: Dictionary = {}       ## hucre -> girdi (cok hucrelinin her hucresi)
var _shown_spurs: Dictionary = {}    ## "id:hucre" -> true: dirsegi cizilmis kenar hucresi
var _shown_box := Rect2i()           ## girdilerin kapladigi alan (bolgeler haric)
var _shown_any := false              ## _shown_box gecerli mi
var layout_adds := 0                 ## eklemeyle guncellenen yerlesim sayisi (test)
var layout_builds := 0               ## bastan kurulan yerlesim sayisi (test)
const LINK_STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1)]


## Tasarimda taslaga modul eklendi ve baska hicbir sey degismediyse yalniz
## eklenenleri cizer (true). Eski girdilerin hepsi aynen durmali, yeniler taslak
## (ADD) olmali; degilse false doner ve yerlesim bastan kurulur. Taslak modulun
## baglantilari da taslaktir: kalici parcalar ve birlesik ag hic degismez.
## Sonuc bastan kurmakla aynidir (tools/ui_smoke.gd ikisini karsilastirir).
## 202 modullu uste bastan kurmak 22 ms, eklemek ~1 ms (PC, 2026-12-28).
func _add_to_layout(entries: Array) -> bool:
	if not _shown_ok or entries.size() < _shown.size():
		return false
	var extra: Array = []
	var same := 0
	for e: Dictionary in entries:
		var look := int(e["look"])
		var old: Variant = _shown.get(int(e.get("id", -1)) * 8 + look)
		if old != null and old == e:
			same += 1
		elif look == Look.ADD and e.has("id"):
			extra.append(e)
		else:
			return false
	if same != _shown.size():
		return false
	# Yeni modulun hucresi ekranda baska bir girdinin olmamali: sokulecek
	# modulun yerine konan taslakta hucre, listede sonra gelen (sokulen) girdide
	# kalir ve baglantilar ona gore cizilir; o durum bastan kurulur.
	var taken := {}
	for e: Dictionary in extra:
		var own: Array = [Vector2i(int(e["x"]), int(e["y"]))]
		own.append_array(e.get("cells", []))
		for c: Vector2i in own:
			var who: Variant = taken.get(c, _shown_at.get(c))
			if who != null and who != e:
				return false
			taken[c] = e
	var cells: Array[Vector2i] = []
	for e: Dictionary in extra:
		var cell := Vector2i(int(e["x"]), int(e["y"]))
		_shown[int(e["id"]) * 8 + Look.ADD] = e
		_shown_at[cell] = e
		cells.append(cell)
		for c: Vector2i in e.get("cells", []):
			_shown_at[c] = e
			if c != cell:
				cells.append(c)
		_grow_box(e, cell)
		_add_ghost(e, cell, ModuleArt.mesh_for(String(e.get("art", e["def"]))),
			_module_xf(e, cell, Basis(Vector3.UP, float(e.get("yaw", 0.0)))), Look.ADD)
	# Yeni hucrelerin dort yanindaki baglantilar (her cift bir kez).
	var solid: Array = []
	var want := {}
	var done := {}
	for cell in cells:
		for step in LINK_STEPS:
			for from: Vector2i in [cell, cell - step]:
				var pk := Vector3i(from.x, from.y, step.x)
				if not done.has(pk):
					done[pk] = true
					_link_pair(solid, from, step, want)
	_add_spurs(solid, want)
	_batch_flush()
	_set_bounds()
	_rebuild_grid()
	layout_adds += 1
	return true


## Girdinin hucresini ve (varsa) alanini yerlesimin kutusuna katar.
func _grow_box(e: Dictionary, cell: Vector2i) -> void:
	var r := Rect2i(cell, Vector2i(1, 1))
	if e.has("foot"):
		var f: Dictionary = e["foot"]
		r = r.merge(Rect2i(int(f["x0"]), int(f["y0"]), int(f["x1"]) - int(f["x0"]) + 1, int(f["y1"]) - int(f["y0"]) + 1))
	_shown_box = _shown_box.merge(r) if _shown_any else r
	_shown_any = true


## Izgara ve kamera sinirlari: girdilerin kutusu + bolgeler.
func _set_bounds() -> void:
	var b := _shown_box
	var first := not _shown_any
	for z in _zones:
		if z.get("hull", false):
			continue  # govde alani bos bir plan: kamera sinirina girmez
		var zr := Rect2i(int(z["x0"]), int(z["y0"]), int(z["x1"]) - int(z["x0"]) + 1, int(z["y1"]) - int(z["y0"]) + 1)
		b = zr if first else b.merge(zr)
		first = false
	_bounds = b


## Yeniden duzenleme onizlemesi (Look.MOVE) ussun butun modullerini ayni anda
## taslak gosterir. Her biri ayri dugum olunca 329 modullu us 6485 cizim cagrisi
## yapiyordu; ayni ag tek MultiMesh'te toplanir (ag basina yuzey sayisi kadar
## cagri). Kok sirasi: 0 modul, 1 baglanti, 2 hucre isareti. show_layout'un
## sonunda _batch_flush dugumleri kurar.
var _batch: Array = [{}, {}, {}]      ## kok basina: ag -> [Transform3D, ...]
var _move_mark: PlaneMesh


func _batch_add(ri: int, mesh: Mesh, xf: Transform3D) -> void:
	var by: Dictionary = _batch[ri]
	if not by.has(mesh):
		by[mesh] = []
	(by[mesh] as Array).append(xf)


func _batch_flush() -> void:
	var roots: Array[Node3D] = [_modules_root, _links_root, _marks_root]
	for ri in roots.size():
		var by: Dictionary = _batch[ri]
		for mesh: Mesh in by.keys():
			var xfs: Array = by[mesh]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = xfs.size()
			for i in xfs.size():
				mm.set_instance_transform(i, xfs[i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.material_override = _cell_mats[Look.MOVE] if ri == 2 else _ghost_mats[Look.MOVE]
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			roots[ri].add_child(node)
		by.clear()


## Kalici olmayan (taslak, sokulecek, insaattaki) modulun yari saydam govdesi
## ve hucre isareti.
func _add_ghost(e: Dictionary, cell: Vector2i, mesh: Mesh, mxf: Transform3D, look: int) -> void:
	if look == Look.MOVE:
		if _move_mark == null:
			_move_mark = PlaneMesh.new()
			_move_mark.size = Vector2(CELL * 0.92, CELL * 0.92)
		_batch_add(0, mesh, mxf)
		_batch_add(2, _move_mark, Transform3D(Basis(), cell_to_world(cell) + Vector3(0, 0.03, 0)))
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = mxf
	mi.material_override = _ghost_mats[look]
	if look == Look.BUILD:
		# Insaat ilerledikce koyulasir (set_build_progress).
		var bm: StandardMaterial3D = (_ghost_mats[look] as StandardMaterial3D).duplicate()
		bm.albedo_color.a = _build_alpha(float(e.get("progress", 0.0)))
		mi.material_override = bm
		_build_mats[int(e["id"])] = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark_cell(cell, look)
	_modules_root.add_child(mi)


## cell ile dogu / guney komsusu (cell + step) arasindaki baglanti. Cok hucreli
## modulun baglanan kenar hucresi want'a yazilir: "id:hucre" -> [girdi, hucre,
## gorunus]; dirsekler sonra, en kalici gorunusle cizilir (_add_spurs).
func _link_pair(solid: Array, cell: Vector2i, step: Vector2i, want: Dictionary) -> void:
	var other := cell + step
	if not _shown_at.has(cell) or not _shown_at.has(other):
		return
	var e: Dictionary = _shown_at[cell]
	var o: Dictionary = _shown_at[other]
	if o == e:
		return
	if _linkable.is_valid() and not _linkable.call(String(e["def"]), String(o["def"])):
		return
	var look := _link_look(int(e["look"]), int(o["look"]))
	if look < 0:
		return
	var pres: bool = _pressurized.get(String(e["def"]), false) and _pressurized.get(String(o["def"]), false)
	var mid := (cell_to_world(cell) + cell_to_world(other)) * 0.5
	var xf := Transform3D(Basis() if step.x == 1 else Basis(Vector3.UP, PI / 2), mid)
	_add_link(solid, ModuleArt.link_mesh(pres), xf, look)
	for side in [[e, cell], [o, other]]:
		var se: Dictionary = side[0]
		var sc: Vector2i = side[1]
		if not se.has("cells"):
			continue
		var sk := "%d:%s" % [int(se["id"]), str(sc)]
		var had: Array = want.get(sk, [])
		if had.is_empty() or LOOK_RANK[look] > LOOK_RANK[int(had[2])]:
			want[sk] = [se, sc, look]


## Dirsekler: kenar hucresine gelen baglantilarin en kalici gorunusuyle, hucre
## basina bir kez. (Eskiden ilk rastlanan baglantinin gorunusu alinirdi: kalici
## bir dirsek, yanina taslak modul konunca taslak gorunuse donup birlesik agi
## bastan kurdurabiliyordu.) Taslak en dusuk siradadir: sonradan eklenen taslak
## baglanti var olan dirsegi degistirmez.
const LOOK_RANK := { Look.OK: 3, Look.BUILD: 2, Look.REMOVE: 1, Look.ADD: 0, Look.MOVE: 0 }

func _add_spurs(solid: Array, want: Dictionary) -> void:
	for sk: String in want.keys():
		if _shown_spurs.has(sk):
			continue
		_shown_spurs[sk] = true
		var w: Array = want[sk]
		_add_spur(solid, w[0], w[1], int(w[2]))


## Ekrandaki yerlesimin ozeti (yalniz test): her dugumun agi, yeri ve
## malzemesi, sirali. Eklemeyle guncellenen sahne ile bastan kurulan bununla
## karsilastirilir.
func layout_signature() -> String:
	var out: PackedStringArray = []
	var roots: Array[Node3D] = [_modules_root, _links_root, _marks_root]
	for ri in roots.size():
		for c in roots[ri].get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.is_queued_for_deletion():
				continue
			# Gunes kanatlari her karede doner: yerlesimin parcasi degil.
			var wing := false
			for w: Array in _solar_wings:
				if w[0] == mi:
					wing = true
			if wing:
				continue
			var mat := "-"
			var mo := mi.material_override
			if mo != null:
				mat = "m%.3f" % (mo as StandardMaterial3D).albedo_color.a if mo is StandardMaterial3D else "?"
				for look: int in _ghost_mats.keys():
					if mo == _ghost_mats[look]:
						mat = "g%d" % look
				for look: int in _cell_mats.keys():
					if mo == _cell_mats[look]:
						mat = "c%d" % look
			var mesh := "isaret" if ri == 2 else str(mi.mesh.get_instance_id())
			out.append("%d|%s|%s|%s" % [ri, mesh, str(mi.transform), mat])
	out.sort()
	return "%s %d\n%s" % [str(_bounds), out.size(), "\n".join(out)]


# --------------------------------------------------------------- iscilik ---

## Insaattaki modulun opakligi: emir verilince %30, bitmeye yakin %80; bitince
## kalici (tam opak) cizilir.
func _build_alpha(progress: float) -> float:
	return 0.3 + 0.5 * clampf(progress, 0.0, 1.0)


## Insaat ilerlemesi: modul id -> 0..1.
func set_build_progress(progress: Dictionary) -> void:
	for id in progress.keys():
		var bm: StandardMaterial3D = _build_mats.get(int(id))
		if bm != null:
			bm.albedo_color.a = _build_alpha(float(progress[id]))


## Iscilerin isi: job = { kind: "build"|"maint", center: Vector3, r } ya da {}.
## robots: istasyondaki robot sayisi (besiklerde bekleyenler dahil).
func set_work(robot_job: Dictionary, robot_n: int, crew_job: Dictionary, crew_n: int, robots: int) -> void:
	if robots != _robot_total:
		_robot_total = robots
		_workers.set_homes(_workers._robot_homes, _workers._crew_homes, robots)
	_workers.set_jobs(_ship_job(robot_job), robot_n, _ship_job(crew_job), crew_n)


## Kizak isi ve kizakta gemi varsa: isciler kizagin degil gemi govdesinin
## dibinde calisir (govdenin cevresinde elips).
func _ship_job(job: Dictionary) -> Dictionary:
	if job.is_empty() or job["kind"] != "build" or not _slip_ships.has(int(job.get("module", 0))):
		return job
	var root: Node3D = _slip_ships[int(job["module"])]["root"]
	if not is_instance_valid(root):
		return job
	var box: Variant = _world_box(root)
	if box == null:
		return job
	var b := box as AABB
	var out := job.duplicate()
	var c := b.get_center()
	out["center"] = Vector3(c.x, c.y - ModuleArt.AXIS, c.z)
	out["rx"] = b.size.x * 0.5 + 1.0
	out["rz"] = b.size.z * 0.5 + 1.0
	return out


# ----------------------------------------------------------------- gemiler ---

## Siparis indi: gemi gelir, kenetlenir, bekler, gider. berth = dok modul id'si
## (0 = bilinmiyor, en bos agiz); dokun bos agzi (ust, sonra alt) secilir.
## kind: "cargo" ya da "tanker".
func ship_arrive(berth: int, kind: String, from_earth := true, start := -1.0, info := {}) -> void:
	_traffic.arrive(berth, kind, from_earth, start, info)


## Oyun saati (tick + kesir) ve yanasma suresi: yanasma animasyonu bunlara
## baglidir, kargo kenetlenme aninda aktarilir.
func set_ship_clock(now: float, dock_ticks: int) -> void:
	_traffic.sim_now = now
	_traffic.dock_ticks = float(dock_ticks)


## Alcak irtifa titremesi, 0..1 (0 = yok). Istasyon govdesi, baglantilar ve
## gemiler birlikte sarsilir; Dunya ve kamera kipirdamaz.
func set_shake(strength: float) -> void:
	_shake = clampf(strength, 0.0, 1.0)


## Titremenin bu karedeki ofseti: hafif bir sarsintiyla baslar, irtifa
## dustukce genligi ve sikligi artar. Birkac sinusun toplami gurultu gibi okunur.
func _apply_shake(delta: float) -> void:
	var roots: Array[Node3D] = [_modules_root, _links_root, _marks_root, _traffic]
	for n in _held:
		roots.append(n as Node3D)       # ekrandaki eski sahne de birlikte sarsilir
	if _shake <= 0.0:
		if _shake_t != 0.0:
			_shake_t = 0.0
			for r in roots:
				r.position = Vector3.ZERO
				r.rotation = Vector3.ZERO
		return
	_shake_t += delta * lerpf(1.0, 2.2, _shake) * (1.0 if _traffic.time_scale > 0.0 else 0.0)
	var t := _shake_t
	var amp := lerpf(SHAKE_MIN, SHAKE_MAX, pow(_shake, 1.5))
	var off := Vector3(
		sin(t * 47.0) * 0.6 + sin(t * 83.0 + 1.3) * 0.4,
		sin(t * 59.0 + 0.7) * 0.6 + sin(t * 97.0 + 2.1) * 0.4,
		sin(t * 53.0 + 2.9) * 0.6 + sin(t * 71.0 + 0.4) * 0.4) * amp
	var rot := Vector3(sin(t * 41.0 + 1.1), sin(t * 37.0 + 0.3), sin(t * 43.0 + 2.2)) * amp * SHAKE_TILT
	for r in roots:
		r.position = off
		r.rotation = rot


## Acilista / yuklemede zaten dokta olan kargo: gemi kenetli durur.
func ship_docked(berth: int, kind: String, from_earth := true) -> void:
	_traffic.dock_now(berth, kind, from_earth)


## Kargosu hala dokta (bosaltilamamis) olan doklar: dok id -> kargo sayisi.
## O kadar gemi ayrilmaz.
func set_busy_berths(ids: Dictionary, orders := {}) -> void:
	_traffic.set_busy(ids, orders)


## Gemi animasyonunun hizi (oyun hizina bagli). 0 = durur.
func set_ship_time_scale(s: float, tick_rate := 0.0) -> void:
	_traffic.time_scale = s
	_traffic.tick_rate = tick_rate
	if _workers != null:
		_workers.time_scale = s


func _add_link(solid: Array, mesh: ArrayMesh, xf: Transform3D, look: int) -> void:
	if look == Look.OK:
		solid.append([mesh, xf])
		return
	if look == Look.MOVE:
		_batch_add(1, mesh, xf)
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.material_override = _ghost_mats[look]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_links_root.add_child(mi)


## Cok hucreli modulun kenar hucresine gelen baglantinin modelin icine giden
## kolu: hucre merkezinden modelin uzun eksenine dik bir tunel (ya da kafes)
## ve kosede bir dirsek. Kol govdenin icinde biter, ucu gorunmez.
func _add_spur(solid: Array, e: Dictionary, cell: Vector2i, look: int) -> void:
	var f: Dictionary = e["foot"]
	var center := (cell_to_world(Vector2i(int(f["x0"]), int(f["y0"]))) + cell_to_world(Vector2i(int(f["x1"]), int(f["y1"])))) * 0.5
	var axis := Basis(Vector3.UP, float(e.get("yaw", 0.0))) * Vector3(0, 0, 1)
	var p := cell_to_world(cell)
	var on_axis := center + axis * (p - center).dot(axis)
	var v := on_axis - p
	var pres: bool = _pressurized.get(String(e["def"]), false)
	_add_link(solid, ModuleArt.link_joint_mesh(pres), Transform3D(Basis(), p), look)
	if v.length() < 0.5:
		return
	var ang := atan2(-v.z, v.x)
	var b := Basis(Vector3.UP, ang) * Basis.from_scale(Vector3(v.length() / CELL, 1.0, 1.0))
	_add_link(solid, ModuleArt.link_mesh(pres), Transform3D(b, p + v * 0.5), look)


## Modulun dunya donusumu. Boy basamaklari (docs/15) tabanin modelini
## olcekler: tek hucreli tabaninki alanin ortasina oturur.
func _module_xf(e: Dictionary, cell: Vector2i, turn: Basis) -> Transform3D:
	if not e.has("scale"):
		return Transform3D(turn, cell_to_world(cell))
	var pos := cell_to_world(cell)
	var s := float(e["scale"])
	if not e.get("center", false):
		# Alanli taban (kazici) yere oturur: yalniz yatayda buyur.
		return Transform3D(turn.scaled(Vector3(s, 1.0, s)), pos)
	if e.has("foot"):
		var f: Dictionary = e["foot"]
		pos = (cell_to_world(Vector2i(int(f["x0"]), int(f["y0"]))) + cell_to_world(Vector2i(int(f["x1"]), int(f["y1"])))) * 0.5
	# Govde ekseni tunellerle ayni yukseklikte kalsin (olcek eksenden).
	pos.y -= ModuleArt.AXIS * (s - 1.0)
	return Transform3D(turn.scaled(Vector3.ONE * s), pos)


## Isciler bastan: robotlar yeni yerlesimin besiklerinde, insanlar iceride.
## Istasyon degisince cagrilir (yoksa onceki ussun iscileri buraya ucar).
func reset_workers() -> void:
	_workers.reset()
	_robot_total = 0


## Istasyonun kapladigi hucreler (park yeri bunun disinda).
func layout_bounds() -> Rect2i:
	return _bounds


func clear_ships() -> void:
	_traffic.clear()


## [mesh, transform] ciftlerini malzeme basina birlestirir.
## Dusuk grafik (zayif telefon): gunes golgesi, kaynak isiklari ve
## puskurtmeler kapanir; sahne ve animasyonlar ayni kalir.
func set_low_gfx(on: bool) -> void:
	_sun.shadow_enabled = not on
	_workers.low = on
	_set_earth_layers(not on)


const SPACE_DIR := "res://game/base3d/space/"
var _hd := {}                   ## ad -> sunucudan inen yuksek cozunurluklu doku (HdTex)


func _space_tex(name: String) -> Texture2D:
	return _hd[name] if _hd.has(name) else load(SPACE_DIR + name + ".png")


## Yuksek cozunurluklu doku hazir (main, HdTex.loaded): yerindekinin yerine
## gecer. tex null: paketteki dokuya doner (ayar kapatildi).
func set_hd_tex(name: String, tex: Texture2D) -> void:
	if tex == null:
		_hd.erase(name)
		tex = _space_tex(name)
	else:
		_hd[name] = tex
	if _earth_mat == null:
		return
	match name:
		"earth_day":
			_earth_mat.set_shader_parameter("day_tex", tex)
		"stars":
			_earth_mat.set_shader_parameter("star_tex", tex)
		"earth_clouds":
			if _earth_mat.get_shader_parameter("cloud_tex") != null:
				_earth_mat.set_shader_parameter("cloud_tex", tex)


## Bulut ve gece isiklari katmani. Dusuk grafikte dokular hic yuklenmez
## (yuklenmisse birakilir, bellekten cikar).
func _set_earth_layers(on: bool) -> void:
	_earth_mat.set_shader_parameter("use_layers", on)
	_earth_mat.set_shader_parameter("cloud_tex", _space_tex("earth_clouds") if on else null)
	_earth_mat.set_shader_parameter("night_tex", load(SPACE_DIR + "earth_night.png") if on else null)
	_earth_mat.set_shader_parameter("moon_tex", load(SPACE_DIR + "moon_color.png") if on else null)
	_earth_mat.set_shader_parameter("moon_r", MOON_R)


var _merged_key := ""
var _merged_mesh: ArrayMesh
var _merged_parts: Dictionary = {}     ## parca anahtari -> adet (_merged_mesh'tekiler)
var _merged_node: MeshInstance3D
var _loose_nodes: Array = []           ## birlestirme bitene kadar ayri cizilen parcalar
var _merge_job: Dictionary = {}
const MERGE_BUDGET_MS := 4
## Kare basina birlestirme butcesi (ms). Acilista ana menunun arkasinda main
## bunu yukseltir: ekranda oynanacak bir sey yokken daha buyuk dilim.
var merge_budget_ms := MERGE_BUDGET_MS
## Ayri cizilen parca bu kadar cokken (bir modul sokuldu: butun us ayri ayri
## ciziliyor) kare zaten yavastir; birlestirme karenin yarisina kadar pay alir.
## Sabit 4 ms ile 342 modullu us telefonda 4-5 dakika 2-3 kare/sn kaliyordu:
## is 2,5 sn, kare basina 4 ms = 630 kare (2026-12-29 gunlugu).
const LOOSE_MANY := 200
var loose_many := LOOSE_MANY           ## (test kucuk uste dusurur)
const MERGE_BUDGET_MAX_MS := 200
## Sessiz yenileme sirasinda kare basina butce.
const QUIET_BUDGET_MS := 80
## Sessiz yenileme: tasarim disinda, ayri cizilecek parca LOOSE_MANY'yi
## geciyorsa (bir modul sokuldu, us yeniden duzenlendi: eski agin parcasi
## kalkti, hepsi "yeni") parcalar ayri ayri CIZILMEZ. Ekrandaki sahne (_held)
## kalir, yenisi gizli kurulur ve birlesik agi hazir olunca tek seferde yerine
## gecer. Telefonda 43 modulluk sokum 7 sn boyunca 4053 cizim cagrisi ve
## 1,5 kare/sn idi (2026-12-29 gunlugu, b273); sessiz yenileme ~2 sn surer ve
## o arada kare hizi dusmez. Bedeli: sokulen modul o sure ekranda kalir (main
## "Us yeniden kuruluyor" yazar).
var _held: Array = []                  ## sessiz yenilemede ekranda tutulan eski kokler
var _held_at := 0                      ## tutmaya baslanan an (ms)
## Yerlesim surekli degisip birlestirme hic bitmiyorsa (her degisiklik isi
## bastan baslatir) eski sahne sonsuza dek ekranda kalmasin: bu kadar tutulduktan
## sonraki degisiklikte birakilir, parcalar eskisi gibi ayri cizilir.
const HOLD_MAX_MS := 6000
var _frame_ms := 16
var _frame_at := 0
## Acik: hic birlesik ag yokken de (ilk kurulus) birlestirme karelere bolunur.
var defer_merge := false


## Bekleyen birlestirmenin ilerlemesi, 0..1 (is yoksa 1).
func merge_progress() -> float:
	if _merge_job.is_empty():
		return 1.0
	var parts: Array = _merge_job["parts"]
	var order: Array = _merge_job["order"]
	var i: int = _merge_job["i"]
	if i < parts.size():
		return 0.8 * i / maxf(parts.size(), 1.0)
	var out: ArrayMesh = _merge_job.get("out")
	return 0.8 + 0.2 * (out.get_surface_count() if out != null else 0) / maxf(order.size(), 1.0)


## Acilis on cizimi (ana menunun arkasinda, us ekrani): sahne kat kat
## gorunur olur ki shader derleme ve GPU yuklemesi tek kareye yigilmasin.
## 0: yalniz ortam (gok, yansima haritasi) · 1: + Dunya ve yildizlar ·
## 2: + us · 3: hepsi (gemiler, isciler, bolgeler).
func warm_stage(stage: int) -> void:
	_backdrop.visible = stage >= 1
	# Sessiz yenilemede gorunen eski sahnedir; yenisi hazir olana dek gizli kalir.
	var shown: Array = _held if not _held.is_empty() else [_modules_root, _links_root, _marks_root]
	for n: Node3D in shown:
		n.visible = stage >= 2
	for n: Node3D in [_zones_root, _ships_root, _traffic, _workers]:
		n.visible = stage >= 3


var _merged_station := -1
var _rock_mats: Dictionary = {}
var _merged_by: Dictionary = {}        ## istasyon -> [anahtar, ag, parcalar, suren is]


## Istasyon degisince birlesik ag (varsa yarim kalan birlestirme) saklanir,
## yenisininki geri gelir: donuste us bastan birlestirilmez.
func _use_station(id: int) -> void:
	if id == _merged_station:
		return
	_release_held()
	_shown_ok = false
	if _merged_station >= 0:
		_stash_layout()
		_merged_by[_merged_station] = [_merged_key, _merged_mesh, _merged_parts, _merge_job]
		var had: Array = _merged_by.get(id, ["", ArrayMesh.new(), {}, {}])
		_merged_key = had[0]
		_merged_mesh = had[1]
		_merged_parts = had[2]
		_merge_job = had[3]
	_merged_station = id
	var old: Dictionary = _stash.get(id, {})
	if not old.is_empty():
		for n in old["roots"]:
			(n as Node3D).queue_free()
		_stash.erase(id)


var _stash: Dictionary = {}            ## istasyon -> gizlenmis yerlesim (dugumler ve listeler)
var _stash_key := ""                   ## ekrandaki yerlesimin anahtari
var _homes: Array = [[], []]
var _layout_ports: Dictionary = {}


## Ekrandaki istasyonun dugumlerini gizler; geri donuste yeniden kurulmazlar.
## Birlestirmesi surerken saklanmaz (parcalari ayri cizili).
func _stash_layout() -> void:
	if _stash_key == "" or not _merge_job.is_empty():
		return
	_stash[_merged_station] = { "key": _stash_key, "roots": [_modules_root, _links_root, _marks_root],
		"wings": _solar_wings, "dig": _dig_fx, "mats": _build_mats, "bounds": _bounds, "homes": _homes,
		"ports": _layout_ports, "node": _merged_node }
	for n in _stash[_merged_station]["roots"]:
		(n as Node3D).visible = false
	_solar_wings = []
	_dig_fx = []
	_build_mats = {}
	_modules_root = Node3D.new()
	_links_root = Node3D.new()
	_marks_root = Node3D.new()
	for n in [_modules_root, _links_root, _marks_root]:
		n.visible = not _space_root.visible
		add_child(n)


## Baska istasyondan donuldu ve yerlesim ayni: saklanan sahne geri gelir.
## false: show_layout gerekir.
func restore_layout(station: int, key: String) -> bool:
	if station == _merged_station or String(_stash.get(station, {}).get("key", "")) != key:
		return false
	var s: Dictionary = _stash[station]
	_stash.erase(station)
	_use_station(station)
	_shown_ok = false
	for n in [_modules_root, _links_root, _marks_root]:
		n.queue_free()
	_modules_root = s["roots"][0]
	_links_root = s["roots"][1]
	_marks_root = s["roots"][2]
	for n in s["roots"]:
		n.visible = not _space_root.visible
		n.position = Vector3.ZERO
		n.rotation = Vector3.ZERO
	_solar_wings = s["wings"]
	_wing_sun = Vector3.ZERO
	_dig_fx = s["dig"]
	_build_mats = s["mats"]
	_bounds = s["bounds"]
	_homes = s["homes"]
	_merged_node = s["node"]
	_loose_nodes = []
	_stash_key = key
	_workers.set_homes(_homes[0], _homes[1], _robot_total)
	_layout_ports = s["ports"]
	_traffic.set_ports(_layout_ports)
	_rebuild_grid()
	return true


static func _part_set(keys: Array[String]) -> Dictionary:
	var out := {}
	for k in keys:
		out[k] = int(out.get(k, 0)) + 1
	return out


func _show_merged() -> void:
	_merged_node = MeshInstance3D.new()
	_merged_node.name = "Istasyon"
	_merged_node.mesh = _merged_mesh
	_modules_root.add_child(_merged_node)


## Bekleyen birlestirmeyi kare basina MERGE_BUDGET_MS kadar ilerletir; bitince
## ayri cizilen parcalarin yerine tek ag konur.
func _step_merge() -> void:
	if _merge_job.is_empty():
		return
	var t0 := Time.get_ticks_msec()
	var budget := merge_budget()
	var parts: Array = _merge_job["parts"]
	var tools: Dictionary = _merge_job["tools"]
	var order: Array = _merge_job["order"]
	var i: int = _merge_job["i"]
	while i < parts.size() and Time.get_ticks_msec() - t0 < budget:
		_merge_into(tools, order, parts[i])
		i += 1
	_merge_job["i"] = i
	if i < parts.size():
		return
	# Yuzeyler de kareye bolunur (malzeme basina bir commit).
	var out: ArrayMesh = _merge_job.get("out", ArrayMesh.new())
	_merge_job["out"] = out
	while out.get_surface_count() < order.size():
		if out.get_surface_count() > 0 and Time.get_ticks_msec() - t0 >= budget:
			return
		var m: Material = order[out.get_surface_count()]
		(tools[m] as SurfaceTool).commit(out)
		out.surface_set_material(out.get_surface_count() - 1, m)
	_merged_mesh = out
	_merged_key = _merge_job["key"]
	_merged_parts = _merge_job["set"]
	_merge_job = {}
	for n in _loose_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_loose_nodes = []
	if _merged_node != null and is_instance_valid(_merged_node):
		_merged_node.mesh = out
	else:
		_show_merged()
	_release_held()


## Bu karede birlestirmeye ayrilan sure (ms). Acilista main yonetir
## (merge_budget_ms); sessiz yenilemede sabit; ayri parca cokken son karenin
## yarisi (en cok MERGE_BUDGET_MAX_MS); yoksa MERGE_BUDGET_MS.
func merge_budget() -> int:
	if merge_budget_ms != MERGE_BUDGET_MS:
		return merge_budget_ms
	if not _held.is_empty():
		return QUIET_BUDGET_MS
	if _loose_nodes.size() >= loose_many:
		return clampi(_frame_ms / 2, MERGE_BUDGET_MS, MERGE_BUDGET_MAX_MS)
	return MERGE_BUDGET_MS


## Sessiz yenileme suruyor mu (eski sahne ekranda, yenisi hazirlaniyor)?
func rebuilding() -> bool:
	return not _held.is_empty()


## Sessiz yenilemeden vazgecer (yeni oyun, yukleme): eski sahne hemen kalkar.
func cancel_rebuild() -> void:
	_release_held()


## Ekrandaki kokleri oldugu gibi tutar; yeni yerlesim gizli koklere kurulur.
func _hold_layout() -> void:
	_held = [_modules_root, _links_root, _marks_root]
	_held_at = Time.get_ticks_msec()
	_modules_root = Node3D.new()
	_links_root = Node3D.new()
	_marks_root = Node3D.new()
	for n in [_modules_root, _links_root, _marks_root]:
		n.visible = false
		add_child(n)
	# Eski koklerin dugumleri artik bu listelerde izlenmez (donmez, oynamaz).
	_solar_wings = []
	_dig_fx = []
	_build_mats = {}


## Tutulan eski sahneyi birakir, yenisini gosterir.
func _release_held() -> void:
	if _held.is_empty():
		return
	for n in _held:
		if is_instance_valid(n):
			(n as Node3D).queue_free()
	_held = []
	for n in [_modules_root, _links_root, _marks_root]:
		n.visible = not _space_root.visible


static func _merge_into(tools: Dictionary, order: Array, p: Array) -> void:
	var mesh: ArrayMesh = p[0]
	var xf: Transform3D = p[1]
	# Diziler agin bellekteki kopyasindan gelir: ekran kartindan geri okumak
	# web'de cok yavas (ModuleArt.CpuMesh).
	var src := ModuleArt.cpu_of(mesh)
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		var st: SurfaceTool = tools.get(m)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[m] = st
			order.append(m)
		if mesh.surface_get_array_index_len(i) > 0:
			st.append_from(src, i, xf)
			continue
		# Dizinsiz yuzey dizinlilerin arasina eklenince sessizce kaybolurdu.
		var fix := SurfaceTool.new()
		fix.create_from(src, i)
		fix.index()
		var fixed := ModuleArt.CpuMesh.new()
		fixed.surfaces = [fix.commit_to_arrays()]
		st.append_from(fixed, 0, xf)


static func _merge(parts: Array) -> ArrayMesh:
	var tools: Dictionary = {}           ## Material -> SurfaceTool
	var order: Array = []
	for p in parts:
		_merge_into(tools, order, p)
	var out := ArrayMesh.new()
	for m in order:
		(tools[m] as SurfaceTool).commit(out)
		out.surface_set_material(out.get_surface_count() - 1, m)
	return out


## Iki modul arasindaki baglantinin gorunumu; -1 = cizilmez.
func _link_look(a: int, b: int) -> int:
	if a == Look.REMOVE or b == Look.REMOVE:
		# Sokulen modulun baglantisi da sokulur — ama yeni eklenenle hic kurulmamisti.
		return -1 if (a == Look.ADD or b == Look.ADD or a == Look.MOVE or b == Look.MOVE) else Look.REMOVE
	if a == Look.ADD or b == Look.ADD:
		return Look.ADD
	if a == Look.MOVE or b == Look.MOVE:
		return Look.MOVE
	if a == Look.BUILD or b == Look.BUILD:
		return Look.BUILD
	return Look.OK


func _mark_cell(cell: Vector2i, look: int) -> void:
	if not _cell_mats.has(look):
		return
	var q := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(CELL * 0.92, CELL * 0.92)
	q.mesh = pm
	q.material_override = _cell_mats[look]
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = cell_to_world(cell) + Vector3(0, 0.03, 0)
	_marks_root.add_child(q)


## Insaat kizaklarinin bolgeleri (docs/08 §7): zeminde yari saydam alan ve
## kesik cerceve. Bir sonraki show_layout cagrisindan once verilir; bolgeler
## izgara ve kamera sinirlarina da katilir.
## Kaziyicinin hareketli parcalari: rampada inip cikan tekerlekli kazi araci
## (kepce carki doner), iki robot kol, kulelerde yanip sonen lambalar.
func _add_digger_fx(xf: Transform3D, id: int) -> void:
	var root := Node3D.new()
	root.name = "Kazici%d" % id
	root.transform = xf
	_modules_root.add_child(root)
	var fx := { "root": root, "phase": float(id % 7) * 1.7, "wheels": [], "arms": [], "lamps": [] }
	var cart := MeshInstance3D.new()
	cart.mesh = ModuleArt.dig_cart_mesh()
	root.add_child(cart)
	fx["cart"] = cart
	for wz in [-2.2, 0.0, 2.2]:
		for wx in [-2.6, 2.6]:
			var w := MeshInstance3D.new()
			w.mesh = ModuleArt.dig_wheel_mesh()
			w.position = Vector3(wx, 0.0, wz)
			cart.add_child(w)
			(fx["wheels"] as Array).append(w)
	var bucket := MeshInstance3D.new()
	bucket.mesh = ModuleArt.dig_bucket_mesh()
	bucket.position = Vector3(0, 1.6, -4.8)
	cart.add_child(bucket)
	fx["bucket"] = bucket
	for a in ModuleArt.DIG_ARMS:
		var base := Node3D.new()
		base.position = a + Vector3(0, 0.8, 0)
		root.add_child(base)
		var upper := MeshInstance3D.new()
		upper.mesh = ModuleArt.dig_arm_mesh(4.5)
		base.add_child(upper)
		var fore := MeshInstance3D.new()
		fore.mesh = ModuleArt.dig_arm_mesh(3.6, true)
		fore.position = Vector3(0, 4.5, 0)
		upper.add_child(fore)
		(fx["arms"] as Array).append([base, upper, fore])
	for i in ModuleArt.DIG_LAMPS.size():
		var l := MeshInstance3D.new()
		l.mesh = ModuleArt._sphere(0.35, 8)
		l.material_override = ModuleArt.mat(String(ModuleArt.DIG_LAMPS[i][1]))
		l.position = ModuleArt.DIG_LAMPS[i][0]
		l.set_meta("rate", 0.55 + i * 0.23)
		l.set_meta("phase", i * 0.37)
		root.add_child(l)
		(fx["lamps"] as Array).append(l)
	_dig_fx.append(fx)
	_animate_digger(fx, anim_clock)


## Kazi araci yolu (yerel): guverte ucundan rampadan iner, cukurda kazar,
## geri cikar. Doner [konum, egim, yol (m)].
func _dig_cart_at(t: float) -> Array:
	var top := Vector3(ModuleArt.DIG_RAMP_X, 0.35, ModuleArt.DIG_RAMP_TOP + 3.0)
	var foot := Vector3(ModuleArt.DIG_RAMP_X, ModuleArt.DIG_GROUND + 0.5, ModuleArt.DIG_RAMP_FOOT)
	var pit := Vector3(ModuleArt.DIG_RAMP_X, ModuleArt.DIG_GROUND + 0.5, ModuleArt.DIG_PIT)
	var tilt := atan2(top.y - foot.y, absf(top.z - foot.z))
	var d1 := top.distance_to(foot)
	var d2 := foot.distance_to(pit)
	# Dongu (s): inis 9, kazi 8, cikis 9, guvertede bosaltma 4.
	var c := fposmod(t, 30.0)
	if c < 9.0:
		var u := smoothstep(0.0, 1.0, c / 9.0)
		var s := u * (d1 + d2)
		if s < d1:
			return [top.lerp(foot, s / d1), tilt, s]
		return [foot.lerp(pit, (s - d1) / d2), 0.0, s]
	if c < 17.0:
		# Kazarken yuzeyde hafif ileri geri.
		var wob := sin((c - 9.0) * 1.4) * 0.6
		return [pit + Vector3(0, 0, wob), 0.0, d1 + d2 + wob]
	if c < 26.0:
		var u := smoothstep(0.0, 1.0, (c - 17.0) / 9.0)
		var s := (1.0 - u) * (d1 + d2)
		if s < d1:
			return [top.lerp(foot, s / d1), tilt, s]
		return [foot.lerp(pit, (s - d1) / d2), 0.0, s]
	return [top, tilt, 0.0]


func _animate_digger(fx: Dictionary, clock: float) -> void:
	var t := clock + float(fx["phase"])
	var p: Array = _dig_cart_at(t)
	var cart: MeshInstance3D = fx["cart"]
	cart.position = p[0]
	cart.rotation = Vector3(-float(p[1]), 0, 0)
	for w: MeshInstance3D in fx["wheels"]:
		w.rotation.x = -float(p[2]) / 0.85
	var digging := fposmod(t, 30.0) >= 9.0 and fposmod(t, 30.0) < 17.0
	var bucket: MeshInstance3D = fx["bucket"]
	bucket.rotation.x = -t * (2.4 if digging else 0.5)
	var arms: Array = fx["arms"]
	for i in arms.size():
		var a: Array = arms[i]
		var k := t * 0.45 + i * 2.1
		(a[0] as Node3D).rotation.y = sin(k) * 1.3
		(a[1] as Node3D).rotation.x = -0.5 + sin(k * 1.3) * 0.35
		(a[2] as Node3D).rotation.x = 1.1 + sin(k * 1.7 + 0.8) * 0.5
	for l: MeshInstance3D in fx["lamps"]:
		l.visible = fposmod(t * float(l.get_meta("rate")) + float(l.get_meta("phase")), 1.0) < 0.5


func set_zones(zones: Array) -> void:
	_zones = zones
	for c in _zones_root.get_children():
		c.queue_free()
	for z in zones:
		var x0 := int(z["x0"])
		var y0 := int(z["y0"])
		var x1 := int(z["x1"])
		var y1 := int(z["y1"])
		var lo := cell_to_world(Vector2i(x0, y0)) - Vector3(CELL * 0.5, 0, CELL * 0.5)
		var hi := cell_to_world(Vector2i(x1, y1)) + Vector3(CELL * 0.5, 0, CELL * 0.5)
		var q := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(hi.x - lo.x, hi.z - lo.z)
		q.mesh = pm
		var tint := Color(0.4, 0.7, 1.0) if z.get("port", false) else Color(1.0, 0.64, 0.22)
		if z.get("hull", false):
			tint = Color(0.45, 0.95, 0.6)   # basincli govde alani (yesil)
		q.material_override = _flat_mat(Color(tint, 0.10))
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.position = (lo + hi) * 0.5 + Vector3(0, 0.01, 0)
		_zones_root.add_child(q)
		# Cerceve: kesik cizgi, 2 m dolu / 2 m bos.
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINES, _flat_mat(Color(tint, 0.75)))
		var corners := [Vector3(lo.x, 0.04, lo.z), Vector3(hi.x, 0.04, lo.z),
			Vector3(hi.x, 0.04, hi.z), Vector3(lo.x, 0.04, hi.z)]
		for i in 4:
			var a: Vector3 = corners[i]
			var e: Vector3 = corners[(i + 1) % 4]
			var n := int(a.distance_to(e) / 4.0)
			for k in n:
				im.surface_add_vertex(a.lerp(e, float(k) / n))
				im.surface_add_vertex(a.lerp(e, (k + 0.5) / n))
		im.surface_end()
		var frame := MeshInstance3D.new()
		frame.mesh = im
		frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_zones_root.add_child(frame)


## Bolgenin (zone_rect) sol ust kosesi: gemi izgarasinin (0,0) hucresinin
## kuzeybati kenari.
static func zone_origin(zone: Dictionary) -> Vector3:
	return cell_to_world(Vector2i(int(zone["x0"]), int(zone["y0"]))) - Vector3(CELL * 0.5, 0, CELL * 0.5)


## Zemin noktasinin bolgedeki gemi hucresi (izgara disindaysa (-1,-1)).
static func ship_cell_at(zone: Dictionary, p: Vector3, size: int) -> Vector2i:
	var o := zone_origin(zone)
	var c := Vector2i(floori((p.x - o.x) / ModuleArt.SHIP_CELL), floori((p.z - o.z) / ModuleArt.SHIP_CELL))
	if c.x < 0 or c.y < 0 or c.x >= size or c.y >= size:
		return Vector2i(-1, -1)
	return c


## Kizaklardaki gemiler: [{ zone, design: [{p,x,y,w,h,i}], look, hatch? }].
## Look.OK bitmis gemi, BUILD insaatta, ADD tasarimdaki taslak. hatch: govde
## kapaklarinin acikligi 0..1 (tasarimdaki taslakta acik, ic gorunsun).
## Limandaki gemi ve koridor icin: e = { port: Vector2i, up: bool, design?, look,
## motion?, hatch? }; kapaklar set_port_ship_motion ile oynar.
## Gemi koridorun ucunda, istasyon duzlemine paralel durur; halkasinin hucresi
## limanin tam altinda (asteroitte ustunde, gemi ters cevrilmis).
func show_ships(list: Array) -> void:
	_note_ship_poses()
	for c in _ships_root.get_children():
		c.queue_free()
	_park_ships.clear()
	_place_parking(list)
	_port_ships.clear()
	_slip_ships.clear()
	_hold_ships.clear()
	for e in list:
		var look: int = e["look"]
		var root := Node3D.new()
		_ships_root.add_child(root)
		if e.has("info"):
			root.set_meta("info", e["info"])
		if e.has("park"):
			_add_park_ship(root, e)
			continue
		if e.has("hold"):
			_add_hold_ship(root, e)
			continue
		if e.has("port"):
			var up: bool = e["up"]
			var p := cell_to_world(e["port"])
			var depth := PORT_DEPTH * CELL
			var corridor := MeshInstance3D.new()
			corridor.mesh = ModuleArt.port_corridor_mesh(depth - RING_TOP, up)
			corridor.position = p
			_ships_root.add_child(corridor)
			if not e.has("design"):
				root.queue_free()
				continue
			# Halka hucresinin ortasi gemi orijinine gelsin.
			var ring := _ring_center(e["design"])
			if up:
				root.transform = Transform3D(Basis(Vector3(0, 0, 1), PI), p + Vector3(0, depth + 2.0 * ModuleArt.AXIS, 0))
			else:
				root.position = p + Vector3(0, -depth, 0)
			var hatches := _fill_ship(root, -ring, e["design"], look, float(e.get("hatch", 0.0)))
			var ps := { "root": root, "base": root.position, "basis": root.basis, "out": Vector3(0, 1 if up else -1, 0),
				"flames": [], "puffs": [], "hatches": hatches, "hatch": float(e.get("hatch", 0.0)),
				"hatch_clock": anim_clock, "o": -ring, "design": e["design"],
				"far": bool(e.get("far", false)) }
			if e.get("motion", false):
				_add_thrusters(root, -ring, e["design"], ps)
				ps["center"] = _design_center(e["design"]) - ring
			ps["from"] = _glide_start(e)
			_port_ships[e["port"]] = ps
		else:
			# Silindir zemine degmesin: gemi besigin ustunde, lift kadar yukarida.
			var hull := ModuleArt.ship_hull(e["design"], ship_accent(e["design"]))
			var lift: float = hull["lift"]
			root.position = zone_origin(e["zone"]) + Vector3(0, lift, 0)
			_fill_ship(root, Vector3.ZERO, e["design"], look, float(e.get("hatch", 0.0)))
			if (e["zone"] as Dictionary).has("module"):
				_slip_ships[int(e["zone"]["module"])] = { "root": root, "o": Vector3.ZERO, "design": e["design"] }
			if lift > 0.0:
				var cradle := MeshInstance3D.new()
				cradle.mesh = ModuleArt.ship_cradle_mesh(hull["hatches"], lift)
				if look != Look.OK:
					cradle.material_override = _ghost_mats[look]
					cradle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(cradle)


## Limani bekleyen gemi: limanin yanasma baslangic noktasinda (sira ile yana
## kayar). e = { hold: hucre, up, design, look, slot }.
func _add_hold_ship(root: Node3D, e: Dictionary) -> void:
	var up: bool = e["up"]
	var p := cell_to_world(e["hold"])
	var depth := PORT_DEPTH * CELL
	var ring := _ring_center(e["design"])
	if up:
		root.transform = Transform3D(Basis(Vector3(0, 0, 1), PI), p + Vector3(0, depth + 2.0 * ModuleArt.AXIS, 0))
	else:
		root.position = p + Vector3(0, -depth, 0)
	_fill_ship(root, -ring, e["design"], int(e["look"]), 0.0)
	var out := Vector3(0, 1 if up else -1, 0)
	var nose := (root.basis * Vector3(0, 0, -1)).normalized()
	var side := (root.basis * Vector3(1, 0, 0)).normalized()
	var slot := int(e.get("slot", 0))
	var hold := root.position + out * PORT_APPROACH_OUT - nose * PORT_APPROACH_AFT \
		+ side * (HOLD_SPACING * slot) + out * (12.0 * slot)
	root.position = hold
	_hold_ships[slot] = { "root": root, "hold": hold, "nose": nose, "o": -ring, "design": e["design"] }


# ----------------------------------------------------------------- park yeri ---
# Safak'ta (ve asteroitte) isi olmayan ya da pencere bekleyen gemiler, limanlara
# en uzak kenarin disinda yan yana durur. Yalniz goruntu: sim gemiyi "istasyonun
# yakininda bekliyor" bilir, yerini ve suzulmesini bilmez.

const PARK_GAP := 50.0                ## istasyonun kenarindan ilk siraya (m)
const PARK_SPACING := 45.0            ## yan yana iki gemi arasi (m)
const PARK_ROW := 60.0                ## arka siraya (m)
const PARK_PER_ROW := 5
const PARK_DIP := 40.0                ## suzulurken istasyon duzleminden uzaklasma (m)

var _park_ships: Dictionary = {}      ## gemi id -> { root, spot, basis, o, design, flames, puffs, hatches, from, out }
var _park_at := Vector3.ZERO          ## ilk siranin ortasi
var _park_dir := Vector3.RIGHT        ## istasyondan disari
var _ship_last: Dictionary = {}       ## gemi id -> { pos, quat, hatch }: son cizilen yeri
var _glides: Dictionary = {}          ## gemi id -> [sira no, suzulmenin baslangici]


## Sahne yeniden kurulmadan once gemilerin yeri alinir: suzulme oradan baslar.
func _note_ship_poses() -> void:
	_ship_last = {}
	for d: Dictionary in _port_ships.values() + _hold_ships.values() + _park_ships.values():
		if not d.has("design") or not is_instance_valid(d["root"]):
			continue
		var root := d["root"] as Node3D
		var info: Dictionary = root.get_meta("info", {})
		if info.has("ship"):
			_ship_last[int(info["ship"])] = { "pos": root.transform * (_design_center(d["design"]) + (d["o"] as Vector3)),
				"quat": root.basis.get_rotation_quaternion(), "hatch": float(d.get("hatch", 0.0)) }


## Park yeri: istasyonun dort kenarindan, limanlara ve doklara en uzak olani.
func _place_parking(list: Array) -> void:
	var half := Vector3(CELL * 0.5, 0, CELL * 0.5)
	var lo := cell_to_world(_bounds.position) - half
	var hi := cell_to_world(_bounds.end - Vector2i.ONE) + half
	var mid := (lo + hi) * 0.5
	var busy: Array[Vector3] = []
	for e in list:
		if e.has("port"):
			busy.append(cell_to_world(e["port"]))
	var best := -1.0
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var at := mid + d * (absf(d.dot(hi - lo)) * 0.5 + PARK_GAP)
		var near := 1.0e9
		for b in busy:
			near = minf(near, at.distance_to(Vector3(b.x, at.y, b.z)))
		if near > best + 0.5:
			best = near
			_park_at = at
			_park_dir = d
	for id in _glides.keys():
		if not list.any(func(e: Dictionary) -> bool: return int(e.get("info", {}).get("ship", -1)) == id):
			_glides.erase(id)


## Suzulmenin baslangici; e.glide ayni kaldikca sahne yeniden kurulsa da degismez.
func _glide_start(e: Dictionary) -> Dictionary:
	var no := int(e.get("glide", 0))
	if no == 0:
		return {}
	var id := int(e["info"]["ship"])
	if int((_glides.get(id, [0]) as Array)[0]) != no:
		_glides[id] = [no, _ship_last.get(id, {})]
	return _glides[id][1]


## Suzulen geminin ortasi ve durusu: istasyon duzleminden uzaklasip (out)
## altindan (asteroitte ustunden) dolasir, hedefe ayni yonden girer.
static func _glide_pose(from: Dictionary, to: Vector3, quat: Quaternion, out: Vector3, u: float) -> Array:
	var a: Vector3 = from["pos"]
	var dip := out * (PARK_DIP + a.distance_to(to) * 0.1)
	var e := smoothstep(0.0, 1.0, u)
	return [a.bezier_interpolate(a + dip, to + dip, to, e),
		Basis((from["quat"] as Quaternion).slerp(quat, smoothstep(0.2, 0.8, u)))]


## Park etmis gemi. e = { park: sira no, up, design, look, info, glide? }.
## Siralar ortadan iki yana dolar; burun istasyondan disari bakar.
func _add_park_ship(root: Node3D, e: Dictionary) -> void:
	var slot := int(e["park"])
	var col := slot % PARK_PER_ROW
	var step := float((col + 1) / 2) * (1.0 if col % 2 == 1 else -1.0)
	var up: bool = e["up"]
	var spot := _park_at + _park_dir * (PARK_ROW * (slot / PARK_PER_ROW)) \
		+ _park_dir.cross(Vector3.UP) * (PARK_SPACING * step)
	spot.y = (PORT_DEPTH * CELL if up else 0.0) + ModuleArt.AXIS
	var o := -_design_center(e["design"])
	root.basis = Basis.looking_at(_park_dir, Vector3.UP)
	root.position = spot
	var hinges := _fill_ship(root, o, e["design"], int(e["look"]), 0.0)
	var ps := { "root": root, "spot": spot, "basis": root.basis, "o": o, "design": e["design"], "hatches": hinges,
		"flames": [], "puffs": [], "from": _glide_start(e), "out": Vector3(0, 1 if up else -1, 0) }
	_add_thrusters(root, o, e["design"], ps)
	_park_ships[int(e["info"]["ship"])] = ps


## Park eden gemi: GLIDE u 0..1 son gorulen yerinden park yerine suzulur;
## DEPART u 0..DEPART_SPAN burun yonunde ana motorla uzaklasir.
func set_park_ship_motion(id: int, leaving: bool, u: float) -> void:
	var ps: Dictionary = _park_ships.get(id, {})
	if ps.is_empty() or not is_instance_valid(ps["root"]) or (not leaving and bool(ps.get("still", false))):
		return
	var root: Node3D = ps["root"]
	if leaving:
		root.position = (ps["spot"] as Vector3) + _park_dir * (PORT_DEPART_RUN * 2.0 * pow(maxf(u, 0.0), 2.2))
		_run_thrusters(ps, clampf(u / 0.15, 0.0, 1.0), false)
		return
	u = clampf(u, 0.0, 1.0)
	var from: Dictionary = ps["from"]
	if from.is_empty() or u >= 1.0:
		root.position = ps["spot"]
		root.basis = ps["basis"]
		set_hatches(ps["hatches"], 0.0)
		_run_thrusters(ps, 0.0, false)
		ps["still"] = true
		return
	var pose := _glide_pose(from, ps["spot"], (ps["basis"] as Basis).get_rotation_quaternion(), ps["out"], u)
	root.position = pose[0]
	root.basis = pose[1]
	set_hatches(ps["hatches"], float(from["hatch"]) * (1.0 - clampf(u / 0.1, 0.0, 1.0)))
	_run_thrusters(ps, 0.0, u < 0.3 or u > 0.7)


const BUYER_RUN := 700.0              ## alici gemi yanasmaya bu kadar geriden baslar (m)
const HOLD_SPACING := 55.0            ## bekleyen gemiler arasi (m)
const INBOUND_RUN := 2000.0            ## uzaktan gelen gemi bu kadar geriden gorunur (m)


## Bekleme yerine gelen gemi: u 0 -> 1 (1 = bekleme yerinde). Kictan (motor
## yonunden) gelir, yavaslayarak durur.
func set_hold_ship_motion(slot: int, u: float) -> void:
	var hs: Dictionary = _hold_ships.get(slot, {})
	if hs.is_empty() or not is_instance_valid(hs["root"]):
		return
	var e := 1.0 - clampf(u, 0.0, 1.0)
	(hs["root"] as Node3D).position = (hs["hold"] as Vector3) - (hs["nose"] as Vector3) * (INBOUND_RUN * e * e)


## Limana gelip giden gemi (alici gemi) icin motor alevleri ve RCS
## puskurmeleri: her motor parcasinin agzinda bir alev, kokpitin ve ilk motor
## sirasinin cevresinde dorder itici. Hepsi gizli baslar.
func _add_thrusters(root: Node3D, o: Vector3, design: Array, ps: Dictionary) -> void:
	var drop := SphereMesh.new()
	drop.radius = 0.5
	drop.height = 1.0
	drop.radial_segments = 12
	drop.rings = 6
	var puff := SphereMesh.new()
	puff.radius = 0.3
	puff.height = 0.6
	puff.radial_segments = 8
	puff.rings = 4
	var aft: int = -1000000
	for part in design:
		if String(part["p"]).begins_with("engine"):
			aft = maxi(aft, int(part["y"]))
	for part in design:
		var pid := String(part["p"])
		var c := o + Vector3((int(part["x"]) + int(part["w"]) * 0.5) * ModuleArt.SHIP_CELL, ModuleArt.AXIS,
			(int(part["y"]) + int(part["h"]) * 0.5) * ModuleArt.SHIP_CELL)
		if pid.begins_with("engine"):
			var f := MeshInstance3D.new()
			f.mesh = drop
			f.material_override = ModuleArt.mat("flame")
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			f.position = c + Vector3(0, 0, ENGINE_MOUTH)
			f.set_meta("mouth", f.position.z)
			f.visible = false
			root.add_child(f)
			ps["flames"].append(f)
		if pid == "cockpit" or (pid.begins_with("engine") and int(part["y"]) == aft and (ps["puffs"] as Array).size() < 8):
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var q := MeshInstance3D.new()
				q.mesh = puff
				q.material_override = ModuleArt.mat("puff")
				q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				q.position = c + Vector3(d.x * 1.9, d.y * 1.7, -0.4 if pid == "cockpit" else -1.4)
				q.set_meta("shape", Vector3(1.0 + absf(d.x) * 1.6, 1.0 + absf(d.y) * 1.6, 1.0))
				q.visible = false
				root.add_child(q)
				ps["puffs"].append(q)


## Tasarimin kapladigi alanin ortasi (gemi koku cercevesinde, halka kaydirilmadan).
func _design_center(design: Array) -> Vector3:
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for part in design:
		lo = lo.min(Vector2(int(part["x"]), int(part["y"])))
		hi = hi.max(Vector2(int(part["x"]) + int(part["w"]), int(part["y"]) + int(part["h"])))
	var c := (lo + hi) * 0.5 * ModuleArt.SHIP_CELL
	return Vector3(c.x, ModuleArt.AXIS, c.y)


## Motor agzinin parca merkezine uzakligi (m, +Z; ModuleArt motor cani).
const ENGINE_MOUTH := 0.4 + ModuleArt.ENGINE_BELL
const HATCH_SECONDS := 1.6            ## kenetlenince kapaklarin acilma suresi (gercek saniye)
const HATCH_ANGLE := deg_to_rad(105.0)
const DEPART_CLOSE := 0.12            ## ayrilmanin ilk bu kadari: kapaklar kapanir, gemi bekler

enum PortMotion { APPROACH, DOCKED, DEPART }

const PORT_APPROACH_OUT := 12.0       ## yanasma: koridordan disari baslangic (m)
const PORT_APPROACH_AFT := 34.0       ## yanasma: kictan (motor yonunden) gelis (m)
const PORT_BACK_OUT := 10.0           ## ayrilma: iticilerle geri cekilme (m)
const PORT_DEPART_RUN := 160.0        ## ayrilma: ana motorla burun yonunde, ilk yanasma suresinde (m)
## Ayrilma, yanasma suresinin bu kati surer: gemi ayni ivmeyle ~2 km uzaklasana
## kadar cizilir (istasyon da gorunur kalir). u 0..DEPART_SPAN.
const DEPART_SPAN := 2.0


## Limana gelip giden geminin konumu, iticileri ve kapaklari. APPROACH: u 0..1
## boyunca kictan ve disaridan suzulerek gelir, yavaslarken RCS puskurur;
## kapaklar kapali. DOCKED: kenetli; govde kapaklari HATCH_SECONDS icinde
## acilir, ic yapi gorunur. DEPART: once kapaklar kapanir, sonra iticilerle
## koridordan geri cekilir, RCS ile yarim tur doner (burnu istasyondan disa),
## sonra ana motor yanar ve hizlanarak uzaklasir.
func set_port_ship_motion(cell: Vector2i, motion: int, u: float) -> void:
	var ps: Dictionary = _port_ships.get(cell, {})
	if ps.is_empty() or not is_instance_valid(ps["root"]):
		return
	var root: Node3D = ps["root"]
	var base: Vector3 = ps["base"]
	var out: Vector3 = ps["out"]
	var basis0: Basis = ps["basis"]
	var nose := (basis0 * Vector3(0, 0, -1)).normalized()
	# APPROACH'ta u < 0: gemi hala uzaktan geliyor (-1 = INBOUND_RUN geride).
	u = clampf(u, -1.0 if motion == PortMotion.APPROACH else 0.0, DEPART_SPAN if motion == PortMotion.DEPART else 1.0)
	var clock_now := anim_clock
	var dt := clampf(clock_now - float(ps.get("hatch_clock", clock_now)), 0.0, 0.5)
	ps["hatch_clock"] = clock_now
	var hatch: float = ps.get("hatch", 0.0)
	match motion:
		PortMotion.APPROACH:
			hatch = 0.0
		PortMotion.DOCKED:
			hatch = minf(1.0, hatch + dt / HATCH_SECONDS)
		PortMotion.DEPART:
			hatch = minf(hatch, 1.0 - clampf(u / DEPART_CLOSE, 0.0, 1.0))
			u = maxf((u - DEPART_CLOSE) / (1.0 - DEPART_CLOSE), 0.0)
	ps["hatch"] = hatch
	set_hatches(ps["hatches"], hatch)
	if motion == PortMotion.DEPART and u <= 0.0:
		motion = PortMotion.DOCKED
	var pos := base
	var basis := basis0
	var thrust := 0.0
	var rcs := false
	match motion:
		PortMotion.APPROACH:
			var e := 1.0 - maxf(u, 0.0)
			pos = base + out * (PORT_APPROACH_OUT * e * e) - nose * (PORT_APPROACH_AFT * e * e * e)
			if u < 0.0:
				pos -= nose * (INBOUND_RUN * u * u)
			if ps.get("far", false):
				# Alici gemi: uzaktan gelir, bekleme yerine yavaslayarak varir.
				pos -= nose * (BUYER_RUN * pow(e, 6.0))
			rcs = u > 0.55 or (u > 0.2 and u < 0.27)
			var from: Dictionary = ps.get("from", {})
			if not from.is_empty():
				# Park yerinden gelen gemi: oradan suzulerek yanasir.
				var mid0: Vector3 = ps.get("center", Vector3.ZERO)
				var pose := _glide_pose(from, base + basis0 * mid0, basis0.get_rotation_quaternion(), out, maxf(u, 0.0))
				pos = (pose[0] as Vector3) - basis0 * mid0
				basis = pose[1]
		PortMotion.DEPART:
			if u < 0.25:
				var k := u / 0.25
				pos = base + out * (PORT_BACK_OUT * k * k * (3.0 - 2.0 * k))
				rcs = k < 0.3 or k > 0.85
			elif u < 0.5:
				var k := (u - 0.25) / 0.25
				pos = base + out * PORT_BACK_OUT
				basis = Basis(out, PI * k * k * (3.0 - 2.0 * k)) * basis0
				rcs = k < 0.25 or k > 0.75
			else:
				var w := (u - 0.5) / 0.5
				basis = Basis(out, PI) * basis0
				pos = base + out * PORT_BACK_OUT - nose * (PORT_DEPART_RUN * pow(w, 2.2))
				thrust = clampf(w / 0.15, 0.0, 1.0)
	# Donus gemi govdesinin ortasi etrafinda: orta nokta yerinde kalir.
	var center: Vector3 = ps.get("center", Vector3.ZERO)
	root.basis = basis
	root.position = pos + basis0 * center - basis * center
	_run_thrusters(ps, thrust, rcs)


## Motor alevleri (thrust 0..1) ve RCS puskurmeleri.
func _run_thrusters(ps: Dictionary, thrust: float, rcs: bool) -> void:
	var clock := anim_clock
	var i := 0
	for f in ps["flames"]:
		var fl := f as MeshInstance3D
		fl.visible = thrust > 0.01
		if fl.visible:
			var length := lerpf(2.0, 11.0, thrust) * (1.0 + 0.12 * sin(clock * 37.0 + i * 1.7))
			fl.scale = Vector3(3.0, 3.0, length)
			fl.position.z = float(fl.get_meta("mouth")) + length * 0.5
		i += 1
	i = 0
	for q in ps["puffs"]:
		var pm := q as MeshInstance3D
		var on := rcs and fposmod(clock * 6.0 + i * 0.37, 1.0) < 0.45
		pm.visible = on
		if on:
			pm.scale = (pm.get_meta("shape") as Vector3) * (0.75 + 0.5 * fposmod(clock * 17.0 + i, 1.0))
		i += 1


const PORT_DEPTH := 3                 ## liman koridoru, istasyon hucresi (docs/11 G9)
const RING_TOP := 1.85                ## halkanin kenetlenme agzi, eksenden yukari (m)


func _ring_center(design: Array) -> Vector3:
	for part in design:
		if String(part["p"]) == "dock_ring":
			return Vector3((int(part["x"]) + 0.5) * ModuleArt.SHIP_CELL, 0, (int(part["y"]) + 0.5) * ModuleArt.SHIP_CELL)
	return Vector3.ZERO


## Gemiyi cizer: parcalar, govde kaplamasi, omurga, baglantilar ve kapaklar.
## Doner: kapak kanatlarinin menteseleri [{ node, dir }] (set_hatches icin).
## Bitmis gemi tek agdir (~50 ayri parca yerine): kapaklar kapaliyken onlar da
## agin icindedir, acilirken ayri dugumler devralir (set_hatches).
func _fill_ship(root: Node3D, o: Vector3, design: Array, look: int, hatch := 0.0) -> Array:
	var hull := ModuleArt.ship_hull(design, ship_accent(design))
	if look == Look.OK:
		return _fill_whole_ship(root, o, design, hull, hatch)
	var shell := MeshInstance3D.new()
	shell.mesh = hull["mesh"]
	shell.position = o
	shell.material_override = _ghost_mats[look]
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shell)
	var hinges: Array = []
	for h in hull["hatches"]:
		var c := h as Dictionary
		var r: float = c["r"]
		var length: float = float(c["z1"]) - float(c["z0"])
		var leaf_mesh := ModuleArt.ship_shell_leaf_mesh(r, length)
		for dir in [1.0, -1.0]:
			var pivot := Node3D.new()
			pivot.position = o + Vector3(float(c["cx"]) - dir * r, ModuleArt.AXIS, (float(c["z0"]) + float(c["z1"])) * 0.5)
			var leaf := MeshInstance3D.new()
			leaf.mesh = leaf_mesh
			leaf.scale = Vector3(dir, 1, 1)
			leaf.material_override = _ghost_mats[look]
			leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(leaf)
			root.add_child(pivot)
			hinges.append({ "node": pivot, "dir": dir })
	set_hatches(hinges, hatch)
	for part in design:
		var w := int(part["w"])
		var h := int(part["h"])
		var mi := MeshInstance3D.new()
		mi.mesh = ModuleArt.ship_part_mesh(String(part["p"]), w, h)
		mi.position = o + Vector3((int(part["x"]) + w * 0.5) * ModuleArt.SHIP_CELL, 0,
			(int(part["y"]) + h * 0.5) * ModuleArt.SHIP_CELL)
		mi.material_override = _ghost_mats[look]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		_add_part_moving(root, String(part["p"]), mi.position, w, h, look)
	_add_ship_links(root, o, design, look)
	return hinges


## Tasarim -> [kapaksiz ag, kapaklari kapali ag]. Ayni tasarimli gemiler paylasir.
var _whole_ships: Dictionary = {}


func _fill_whole_ship(root: Node3D, o: Vector3, design: Array, hull: Dictionary, hatch: float) -> Array:
	var id := str(design)
	if not _whole_ships.has(id):
		_whole_ships[id] = _merge_ship(design, hull)
	var body := MeshInstance3D.new()
	body.position = o
	root.add_child(body)
	var hinges: Array = []
	for h in hull["hatches"]:
		var leaf_mesh := ModuleArt.ship_shell_leaf_mesh(h["r"], float(h["z1"]) - float(h["z0"]))
		for dir: float in [1.0, -1.0]:
			var pivot := Node3D.new()
			pivot.position = o + _hinge_at(h, dir)
			var leaf := MeshInstance3D.new()
			leaf.mesh = leaf_mesh
			leaf.scale = Vector3(dir, 1, 1)
			pivot.add_child(leaf)
			root.add_child(pivot)
			hinges.append({ "node": pivot, "dir": dir, "body": body, "whole": _whole_ships[id] })
	body.mesh = _whole_ships[id][1]
	set_hatches(hinges, hatch)
	for part in design:
		_add_part_moving(root, String(part["p"]), o + _part_at(part), int(part["w"]), int(part["h"]), Look.OK)
	return hinges


static func _hinge_at(h: Dictionary, dir: float) -> Vector3:
	return Vector3(float(h["cx"]) - dir * float(h["r"]), ModuleArt.AXIS, (float(h["z0"]) + float(h["z1"])) * 0.5)


static func _part_at(part: Dictionary) -> Vector3:
	return Vector3((int(part["x"]) + int(part["w"]) * 0.5) * ModuleArt.SHIP_CELL, 0,
		(int(part["y"]) + int(part["h"]) * 0.5) * ModuleArt.SHIP_CELL)


func _merge_ship(design: Array, hull: Dictionary) -> Array:
	var parts: Array = [[hull["mesh"], Transform3D.IDENTITY]]
	for part in design:
		parts.append([ModuleArt.ship_part_mesh(String(part["p"]), int(part["w"]), int(part["h"])),
			Transform3D(Basis.IDENTITY, _part_at(part))])
	var links := Node3D.new()
	_add_ship_links(links, Vector3.ZERO, design, Look.OK)
	for c in links.get_children():
		parts.append([(c as MeshInstance3D).mesh, (c as MeshInstance3D).transform])
	links.free()
	var open := _merge(parts)
	for h in hull["hatches"]:
		var leaf := ModuleArt.ship_shell_leaf_mesh(h["r"], float(h["z1"]) - float(h["z0"]))
		# Karsi kanat aynali degil 180 derece donmus: aynalama yuzleri ters cevirirdi.
		parts.append([leaf, Transform3D(Basis.IDENTITY, _hinge_at(h, 1.0))])
		parts.append([leaf, Transform3D(Basis(Vector3.UP, PI), _hinge_at(h, -1.0))])
	return [open, open if (hull["hatches"] as Array).is_empty() else _merge(parts)]


## Hareketli parca dugumleri (radar canagi, isiklar, inis araci): kokun "anim"
## meta'sinda toplanir; bos uzaydaki gemide _update_work oynatir.
func _add_part_moving(root: Node3D, pid: String, at: Vector3, w: int, h: int, look: int) -> void:
	if pid != "science_deck" and pid != "lander":
		return
	var anim: Dictionary = root.get_meta("anim", { "dish": [], "lights": [], "landers": [] })
	root.set_meta("anim", anim)
	var ghost: Material = null if look == Look.OK else _ghost_mats[look]
	var add := func(mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		n.position = pos
		if ghost != null:
			n.material_override = ghost
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif mat != null:
			n.material_override = mat
		root.add_child(n)
		return n
	var ax := ModuleArt.AXIS
	if pid == "science_deck":
		(anim["dish"] as Array).append(add.call(ModuleArt.science_dish_mesh(), at + Vector3(0, ax + 3.4, -2.6), null))
		var lamps := [["red", 0.6], ["green", 2.4], ["lamp", 4.3], ["green", 5.5]]
		for i in lamps.size():
			var a: float = lamps[i][1]
			var l: MeshInstance3D = add.call(ModuleArt._sphere(0.16, 8),
				at + Vector3(sin(a) * 1.45, ax + 1.95, 0.4 + cos(a) * 1.45), ModuleArt.mat(lamps[i][0]))
			l.set_meta("rate", 0.7 + i * 0.45)
			l.set_meta("phase", i * 0.31)
			(anim["lights"] as Array).append(l)
	else:
		var sx := ModuleArt.SHIP_CELL * w
		var sz := ModuleArt.SHIP_CELL * h
		var body: MeshInstance3D = add.call(ModuleArt.lander_mesh(sx, sz), at + Vector3(0, ax, 0), null)
		var lamp := MeshInstance3D.new()
		lamp.mesh = ModuleArt._sphere(0.14, 8)
		lamp.material_override = ghost if ghost != null else ModuleArt.mat("red")
		lamp.position = Vector3(-1.9, 0.6, 0)
		body.add_child(lamp)
		body.set_meta("home", body.position)
		body.set_meta("lamp", lamp)
		(anim["landers"] as Array).append(body)


## Govde kapaklarini acar (0 kapali, 1 acik): silindirin ust yarisinin iki
## ceyregi yanlardaki menteseleri etrafinda iki yana doner.
static func set_hatches(hinges: Array, t: float) -> void:
	var a := HATCH_ANGLE * smoothstep(0.0, 1.0, t)
	for h in hinges:
		var n: Node3D = h["node"]
		if is_instance_valid(n):
			n.rotation = Vector3(0, 0, a * float(h["dir"]))
			if h.has("body"):
				n.visible = t > 0.0
				(h["body"] as MeshInstance3D).mesh = h["whole"][0 if t > 0.0 else 1]


## Gemi sinifinin serit rengi (ModuleArt.SHIP_ACCENTS): kabin turuncu, kol
## altin, kargo tanki mavi, alet yesil; hicbiri yoksa (alici gemi) kirmizi.
static func ship_accent(design: Array) -> String:
	var has := {}
	for part in design:
		has[String(part["p"])] = true
	if has.has("cabin"):
		return "acc_orange"
	if has.has("robotic_arm"):
		return "acc_gold"
	if has.has("tank_liquid") or has.has("tank_gas") or has.has("tank_cryo"):
		return "acc_blue"
	if has.has("science_deck") or has.has("lander"):
		return "acc_green"
	return "acc_red"


## Komsu parcalar arasi baglantilar: iki basincli parca arasi tunel, digerleri
## kafes. Her ortak kenar (hucre cifti) bir baglanti; omurga zaten kafestir.
## Iki kaplanan parca arasinda baglanti yok: govde onlari birlestirir.
func _add_ship_links(root: Node3D, o: Vector3, design: Array, look: int) -> void:
	var owner := {}
	for k in design.size():
		var part: Dictionary = design[k]
		for dx in int(part["w"]):
			for dy in int(part["h"]):
				owner[Vector2i(int(part["x"]) + dx, int(part["y"]) + dy)] = k
	for c in owner.keys():
		var a: int = owner[c]
		for step in [Vector2i(1, 0), Vector2i(0, 1)]:
			var n: Vector2i = c + step
			if not owner.has(n) or int(owner[n]) == a:
				continue
			var pa := String(design[a]["p"])
			var pb := String(design[owner[n]]["p"])
			if pa == "spine" or pb == "spine":
				continue
			if ModuleArt.SHIP_COVERED.has(pa) and ModuleArt.SHIP_COVERED.has(pb):
				continue
			var press := ModuleArt.SHIP_PRESSURIZED.has(pa) and ModuleArt.SHIP_PRESSURIZED.has(pb)
			var mi := MeshInstance3D.new()
			mi.mesh = ModuleArt.ship_link_mesh(press, step.x == 1)
			var mid := (Vector2(c) + Vector2(n)) * 0.5 + Vector2(0.5, 0.5)
			mi.position = o + Vector3(mid.x * ModuleArt.SHIP_CELL, 0, mid.y * ModuleArt.SHIP_CELL)
			if look != Look.OK:
				mi.material_override = _ghost_mats[look]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)


## Gemi tasarim izgarasi: bolgede size x size yarim hucre; null kapatir.
func set_ship_grid(zone: Variant, size: int = 18) -> void:
	if zone == null:
		_ship_grid.visible = false
		return
	var o := zone_origin(zone)
	var step := ModuleArt.SHIP_CELL
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES, _flat_mat(Color(1.0, 0.72, 0.35, 0.35)))
	for i in size + 1:
		im.surface_add_vertex(o + Vector3(i * step, 0.06, 0))
		im.surface_add_vertex(o + Vector3(i * step, 0.06, size * step))
		im.surface_add_vertex(o + Vector3(0, 0.06, i * step))
		im.surface_add_vertex(o + Vector3(size * step, 0.06, i * step))
	im.surface_end()
	_ship_grid.mesh = im
	_ship_grid.visible = true


## Tepeden bakista dunya kutusunu (x/z, metre) ekranin `region` dikdortgenine
## (piksel, mantiksal) sigdirir. Kamera sinirlamasi uygulanmaz.
func frame_box(box: Rect2, region: Rect2, screen: Vector2) -> void:
	var t := 2.0 * tan(deg_to_rad(_camera.fov) * 0.5)
	var s := minf(region.size.x / maxf(box.size.x, 1.0), region.size.y / maxf(box.size.y, 1.0)) * 0.85
	dist = clampf(screen.y / (s * t), DIST_MIN, DIST_MAX)
	s = screen.y / (dist * t)
	var c := box.get_center()
	var rc := region.get_center()
	target = Vector3(c.x - (rc.x - screen.x * 0.5) / s, 0, c.y - (rc.y - screen.y * 0.5) / s)
	_update_camera()


## Kamerayi bir noktaya ve uzakliga getirir (gemi tasarimi).
func look_at_point(p: Vector3, distance: float) -> void:
	target = Vector3(p.x, 0, p.z)
	dist = clampf(distance, DIST_MIN, DIST_MAX)
	_clamp_target()
	_update_camera()


## Tasarim modunda taslak konabilecek hucreler (silik yesil).
func set_valid_cells(cells: Array) -> void:
	var mm := _valid.multimesh
	mm.instance_count = cells.size()
	for i in cells.size():
		mm.set_instance_transform(i, Transform3D(Basis(), cell_to_world(cells[i]) + Vector3(0, 0.02, 0)))


func _rebuild_grid() -> void:
	var r := _bounds.grow(4)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES, _flat_mat(Color(0.56, 0.71, 1.0, 0.22)))
	var x0 := (r.position.x - 0.5) * CELL
	var x1 := (r.end.x - 0.5) * CELL
	var z0 := (r.position.y - 0.5) * CELL
	var z1 := (r.end.y - 0.5) * CELL
	for i in range(r.position.x, r.end.x + 1):
		var x := (i - 0.5) * CELL
		im.surface_add_vertex(Vector3(x, 0, z0))
		im.surface_add_vertex(Vector3(x, 0, z1))
	for j in range(r.position.y, r.end.y + 1):
		var z := (j - 0.5) * CELL
		im.surface_add_vertex(Vector3(x0, 0, z))
		im.surface_add_vertex(Vector3(x1, 0, z))
	im.surface_end()
	_grid.mesh = im


static func cell_to_world(cell: Vector2i) -> Vector3:
	# Izgarada y guneye artar; 3D'de guney +Z'dir (kamera guneyden kuzeye bakar).
	return Vector3(cell.x * CELL, 0, cell.y * CELL)


static func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))


# ------------------------------------------------------------ mod / isik ---

## Istasyonun bulundugu yer: "leo" altta Dunya, "nea" asteroit yuzeyi, "power"
## guc ussu (bos uzay; Dunya earth_km uzakta kucuk bir kure). Safak disinda
## golge yok, Dunya isigi da yok.
func _show_rock(on: bool) -> void:
	_rock.visible = on
	var m := _rock.material_override as StandardMaterial3D
	if on and m.albedo_texture == null:
		m.albedo_texture = _noise_tex(41, 9.0, 6)


func set_site(kind: String, earth_km := 0.0) -> void:
	_site = kind
	_site_km = earth_km
	# Asteroitte de yildizlar: Dunya uzakta bir nokta.
	_earth_mat.set_shader_parameter("altitude", _earth_far(in_space()))
	# Guc ussu: Dunya butun kure, ussun arkasinda (varsayilan kamera ona bakar).
	var far := kind == "power"
	if far and _earth_mat.get_shader_parameter("globe_tex") == null:
		_earth_mat.set_shader_parameter("globe_tex", load(SPACE_DIR + "earth_globe.png"))
	_earth_mat.set_shader_parameter("globe", far)
	_earth_mat.set_shader_parameter("down", POWER_EARTH_DIR if far else Vector3.DOWN)
	_show_rock(kind == "nea")
	_earthshine.visible = kind == "leo"


## Guc ussunde Dunya'nin yonu: kuzeyde, ufkun 45 derece altinda. Varsayilan
## kamera (guneyden, 39 derece egik) ona dogru bakar; tasarimin tepeden
## bakisinda goruntuye girmez.
const POWER_EARTH_DIR := Vector3(0.0, -0.7071, -0.7071)
## Guc ussu Dunya'ya gore durur (jeosenkron): altindaki boylam sabit (35 D).
const POWER_EARTH_LON := 0.61


## Arka plandaki Dunya'nin uzakligi (km): Safak'ta 400, guc ussunde yerin
## uzakligi, asteroitte ve bos uzayda cok uzak bir nokta.
func _earth_far(space: bool) -> float:
	if space or _site == "nea":
		return 1.5e6
	return maxf(_site_km, 400.0) if _site == "power" else 400.0


func set_design(on: bool) -> void:
	design = on
	_grid.visible = on
	_valid.visible = on
	_hover.visible = false


## Gunesten golgeye gecis yumusak olur; sim yalnizca evet/hayir soyler.
func set_sunlit(sunlit: bool) -> void:
	_sunlit_now = sunlit
	_daylight_goal = _timelapse_light if _timelapse else (1.0 if sunlit else 0.0)


## Akis rejimi: light = yorungede gunesli payin ortalamasi (0..1).
func set_timelapse(on: bool, light: float) -> void:
	if on == _timelapse and is_equal_approx(light, _timelapse_light):
		return
	_timelapse = on
	_timelapse_light = light
	set_sunlit(_sunlit_now)


func timelapse() -> bool:
	return _timelapse


const TRACK_TIMELAPSE_STEP := 0.12    ## time-lapse'ta yer izi esitleme basina en cok (tick)


## Yer izi: Dunya ussun altinda dogu-bati kayar. Gorsel bir hizdir, gercek
## 7,6 km/s degil — gercek hizda yuzey her tick'te 450 km kayardi.
## tick kesirlidir: sunum iki tick arasini kareye gore ara degerler, yoksa
## Dunya saniyede 2-8 kez sicrayarak kayar.
func set_ground_track(tick: float) -> void:
	_sky_tick = tick
	var d := tick - _track_last
	if _track < 0.0 or d < 0.0 or (not _timelapse and d > 30.0):
		_track = tick
	else:
		_track += minf(d, TRACK_TIMELAPSE_STEP) if _timelapse else d
	_track_last = tick
	# Gercek hiz: us 90 tick'te doguya bir tur atar, Dunya da 1440 tick'te
	# (24 saat) doguya doner; yer bize gore batiya, yildizlardan %6 yavas kayar.
	_spin = _track * TAU * (1.0 / float(Fixed.ORBIT_TICKS) - 1.0 / 1440.0) * TRACK_SPEED


func focus_on(cell: Vector2i) -> void:
	_glide_goal = null
	target = cell_to_world(cell)
	_update_camera()


const GLIDE_SPEED := 9.0
var _glide_goal: Variant = null       ## kameranin kaydigi nokta; null = durgun

## Kamera hucreye yumusakca kayar. off: hucrenin ekran ortasindan sapmasi,
## ekran boyunun kesri olarak (menu alt yariyi ortuyorsa yukarida dursun).
func glide_to(cell: Vector2i, off := Vector2.ZERO) -> void:
	# Onceki dokunusun tuttugu zemin unutulur: yoksa gec gelen bir surukleme
	# olayi kamerayi eski yerine geri cekerdi.
	_grab = null
	_moved = false
	_pinch = {}
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var down := Vector3(sin(yaw), 0, cos(yaw))
	var unit := dist * 2.0 * tan(deg_to_rad(_camera.fov) * 0.5)    # ekran boyu, metre
	_glide_goal = cell_to_world(cell) - (side * off.x + down * off.y) * unit


## Hucrenin ekrandaki yeri.
func screen_of(cell: Vector2i) -> Vector2:
	return _camera.unproject_position(cell_to_world(cell))


func gliding() -> bool:
	return _glide_goal != null


## Kare basina ilerleme sinirli: agir bir kareden sonra kamera sicramaz.
func step_glide(delta: float) -> void:
	if _glide_goal == null:
		return
	var goal: Vector3 = _glide_goal
	target = target.lerp(goal, 1.0 - exp(-GLIDE_SPEED * minf(delta, 0.05)))
	if target.distance_to(goal) < 0.05:
		target = goal
		_glide_goal = null
	_update_camera()


func reset_north() -> void:
	yaw = 0.0
	_update_camera()
	camera_turned.emit(yaw)


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _frame_at > 0:
		_frame_ms = now - _frame_at
	_frame_at = now
	_step_merge()
	step_glide(delta)
	anim_clock += delta * maxf(_traffic.time_scale, 0.0)
	# Kamera egimi moda gore yumusakca gecer.
	var goal := PITCH_TOP if (design or top_down) else PITCH_VIEW
	if ship_mode:
		_ship_process(delta)
	else:
		if absf(pitch - goal) > 0.0005:
			pitch = lerpf(pitch, goal, clampf(delta * 6.0, 0.0, 1.0))
			_update_camera()
		_show_highlight(_slip_ships.get(pick_slip, {}) if pick_slip != 0 else {})
		if not _dig_fx.is_empty():
			var clock := anim_clock
			for fx in _dig_fx:
				if is_instance_valid(fx["root"]):
					_animate_digger(fx, clock)
	_keyboard(delta)
	_apply_shake(delta)

	if absf(_daylight - _daylight_goal) > 0.001:
		_daylight = move_toward(_daylight, _daylight_goal, delta * 0.6)
	_apply_daylight()
	_earth_mat.set_shader_parameter("daylight", _daylight)
	# Aci sarilir: oyun saatiyle sinirsiz buyur, golgelendiriciye 32 bit gider.
	# 33 oyun yilinda 1e5 radyani asip yarim derecelik basamaklara
	# yuvarlaniyor, Dunya sicraya sicraya kayiyordu.
	_earth_mat.set_shader_parameter("spin", POWER_EARTH_LON if _site == "power" else fposmod(_spin, TAU))
	_turn_sky(delta)
	_earth_mat.set_shader_parameter("cloud_drift", fposmod(_spin * 0.01, 1.0))
	# Yansima goku yalnizca belirgin degisimde guncellenir (kup harita pahali).
	if absf(_sky_daylight - _daylight) > 0.2 or (_daylight != _sky_daylight and (_daylight == 0.0 or _daylight == 1.0)):
		_sky_daylight = _daylight
		_sky_mat.set_shader_parameter("daylight", _sky_daylight)


## Gunes/golge isigi. Golge gercekte zifiri karanlik; oynanis icin (1) goz
## karanliga alisir gibi pozlama artar, (2) mavimsi gece dolgusu kalir,
## (3) pencereler sicak isikla yanar. Uc da telefonda bedava: yeni isik yok,
## pencere ortak tek malzemenin parlamasi. Parlama OZELLIGI hep aciktir
## (ModuleArt._std), burada yalniz gucu degisir: ozelligi acip kapamak her
## gece basinda shader derletir (web'de donma).
const NIGHT_EXPOSURE := 1.55
const NIGHT_FILL := Color(0.34, 0.41, 0.58)
const WINDOW_GLOW := Color(1.0, 0.62, 0.26)
const STRIP_GLOW := Color(0.72, 0.88, 1.0)
var _applied_daylight := -1.0


func _apply_daylight() -> void:
	if is_equal_approx(_applied_daylight, _daylight):
		return
	_applied_daylight = _daylight
	var night := 1.0 - _daylight
	_sun.light_energy = lerpf(0.04, 2.2, _daylight)
	_earthshine.light_energy = lerpf(0.42, 0.35, _daylight)
	_env.ambient_light_color = NIGHT_FILL
	_env.ambient_light_sky_contribution = lerpf(0.3, 1.0, _daylight)
	_env.ambient_light_energy = lerpf(0.55, 0.55, _daylight)
	_env.tonemap_exposure = lerpf(NIGHT_EXPOSURE, 1.0, _daylight)
	var win := ModuleArt.mat("win") as StandardMaterial3D
	win.emission = WINDOW_GLOW
	win.emission_energy_multiplier = night * 1.2 if night > 0.01 else 0.0
	var strip := ModuleArt.mat("strip") as StandardMaterial3D
	strip.emission = STRIP_GLOW
	strip.emission_energy_multiplier = night * 1.5 if night > 0.01 else 0.0


func _keyboard(delta: float) -> void:
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): v.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): v.y += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): v.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): v.x += 1
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_Q): turn -= 1
	if Input.is_physical_key_pressed(KEY_E): turn += 1
	if v == Vector2.ZERO and turn == 0.0:
		return
	if ship_mode:
		# Gemi ekraninda kaydirma yok: oklar gemiye bakis acisini cevirir.
		_orbit(Vector2(-(v.x + turn) * 1.6 * delta, -v.y * 1.2 * delta))
		return
	if v != Vector2.ZERO:
		var speed := dist * 0.9 * delta
		var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		target += (right * v.x - fwd * v.y) * speed
	if turn != 0.0:
		yaw += turn * 1.6 * delta
		camera_turned.emit(yaw)
	_clamp_target()
	_update_camera()


func _update_camera() -> void:
	if _camera == null:
		return
	var cp := cos(pitch)
	var pos := target + Vector3(sin(yaw) * cp * dist, sin(pitch) * dist, cos(yaw) * cp * dist)
	# Tepeden bakista "yukari" ekseni bakisla cakisir; kuzeyi ekranin ustunde tut.
	var up := Vector3.UP if pitch < 1.5 else Vector3(-sin(yaw), 0, -cos(yaw))
	_camera.look_at_from_position(pos, target, up)
	_camera.v_offset = _frame_dy * dist * tan(deg_to_rad(_camera.fov) * 0.5) if ship_mode else 0.0
	_fit_backdrop()


## Gok: yorungede gunes, yildizlar ve Ay yorunge normali (z) etrafinda doner.
## Yerler ve yonler ortak hesaptan (Ephem) gelir, burada yalniz us'un
## sahnesine cevrilir: us merkezde ve hareketsizdir, gok doner (titreme olmaz).
## Us doguya (+x, pusulada sag) ucar: gunes onde, doguda (+x) dogar, batida
## (-x) batar. Akis rejiminde, asteroitte ve bos uzayda yorunge donusu durur
## (SKY_A0); yildizlar yine yil boyunca Gunes'in arkasindan kayar.
const SKY_A0 := 0.7257                 ## atan2(-SUN_DIR.x, SUN_DIR.y)
const MOON_R := 0.03                   ## Ay'in gorunen yaricapi (radyan; gercegin ~3 kati)


## Panel kanatlari gunese bakar (gunes ~0,3 derece kaymadikca dokunulmaz).
func _turn_wings(sun: Vector3) -> void:
	if _solar_wings.is_empty() or sun.dot(_wing_sun) > 0.99999:
		return
	_wing_sun = sun
	for w in _solar_wings:
		var pxf: Transform3D = w[1]
		var local := pxf.basis.inverse() * sun
		(w[0] as MeshInstance3D).transform = pxf * Transform3D(ModuleArt.solar_wing_basis(local), Vector3.ZERO)


## Ortak hesaptan (Ephem, harita sahnesi): Gunes'in ve Ay'in Dunya'dan yonu.
func set_sky(sun: Vector3, moon: Vector3) -> void:
	_sun_eph = sun
	_moon_eph = moon.normalized()


func _sky_goal() -> float:
	if _timelapse or _site != "leo" or in_space() or _sky_tick < 0.0:
		return SKY_A0
	return Ephem.orbit_angle(_sky_tick)


func _turn_sky(delta: float) -> void:
	_sky_ang = lerp_angle(_sky_ang, _sky_goal(), clampf(delta * 8.0, 0.0, 1.0))
	var frame := Ephem.station_basis(_sky_ang, _sun_eph)
	var sun := (_sun_eph * frame).normalized()    # frame'in tersiyle: us'un sahnesinde
	_sun.basis = Basis.looking_at(-sun, Vector3.UP)
	_turn_wings(sun)
	_earth_mat.set_shader_parameter("sun_dir", sun)
	_earth_mat.set_shader_parameter("star_turn", Ephem.star_basis() * frame)
	var moon := _moon_eph != Vector3.ZERO and _site == "leo" and not in_space()
	_earth_mat.set_shader_parameter("moon_on", moon)
	if moon:
		_earth_mat.set_shader_parameter("moon_dir", _moon_eph * frame)


## Dunya levhasi uzak duzleme yakin durur ve gorus alanini tam kaplar.
func _fit_backdrop() -> void:
	var d := _camera.far * 0.9
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var h := 2.0 * d * tan(deg_to_rad(_camera.fov) * 0.5) * 1.15
	_backdrop.position = Vector3(0, 0, -d)
	_backdrop.scale = Vector3(h * aspect * 0.5 * 1.15, h * 0.5, 1)


func _clamp_target() -> void:
	if ship_mode:
		return
	var lo := cell_to_world(_bounds.position) - Vector3(CELL * 4, 0, CELL * 4)
	var hi := cell_to_world(_bounds.end) + Vector3(CELL * 4, 0, CELL * 4)
	target.x = clampf(target.x, lo.x, hi.x)
	target.z = clampf(target.z, lo.z, hi.z)


# ----------------------------------------------------------------- girdi ---

func _ground_at(screen: Vector2) -> Variant:
	var o := _camera.project_ray_origin(screen)
	var d := _camera.project_ray_normal(screen)
	if absf(d.y) < 1e-4:
		return null
	var t := -o.y / d.y
	if t < 0.0:
		return null
	return o + d * t


func _unhandled_input(event: InputEvent) -> void:
	if input_blocked.is_valid() and bool(input_blocked.call()):
		_touches.clear()
		_pinch = {}
		_grab = null
		_rotating = false
		return
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_on_mouse_motion(event)
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / event.factor)


func _on_mouse_button(e: InputEventMouseButton) -> void:
	match e.button_index:
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				_begin_press(e.position)
			else:
				_end_press(e.position)
		MOUSE_BUTTON_RIGHT:
			_rotating = e.pressed
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed: _zoom(0.88)
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed: _zoom(1.0 / 0.88)


func _on_mouse_motion(e: InputEventMouseMotion) -> void:
	if _rotating:
		_turn(-e.relative.x * 0.008)
		return
	if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_drag_to(e.position)
	elif design:
		_show_hover(e.position)


func _on_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		_touches[e.index] = e.position
		if _touches.size() == 1:
			_begin_press(e.position)
		else:
			_grab = null
			_moved = true
			_pinch = _pinch_info()
	else:
		var was_single := _touches.size() == 1
		_touches.erase(e.index)
		if was_single:
			_end_press(e.position)
		elif _touches.size() == 1:
			# Iki parmaktan birine donuldu: kalan parmakla kaydirmaya devam et.
			var p: Vector2 = _touches.values()[0]
			_grab = _ground_at(p)
		_pinch = {}


func _on_drag(e: InputEventScreenDrag) -> void:
	# Basisi burada gorulmeyen parmak (menude basladi) sahneyi oynatmaz.
	if not _touches.has(e.index):
		return
	_touches[e.index] = e.position
	if _touches.size() == 1:
		_drag_to(e.position)
	elif _touches.size() == 2 and not _pinch.is_empty():
		var now := _pinch_info()
		_zoom(_pinch["d"] / maxf(now["d"], 1.0))
		_turn(wrapf(now["a"] - _pinch["a"], -PI, PI))
		_pinch = now


func _pinch_info() -> Dictionary:
	var pts: Array = _touches.values()
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	return { "d": a.distance_to(b), "a": atan2(b.y - a.y, b.x - a.x) }


func _begin_press(p: Vector2) -> void:
	_glide_goal = null
	_press_on_ui = ui_at.is_valid() and bool(ui_at.call(p))
	_press_pos = p
	_last_drag = p
	_moved = false
	_grab = _ground_at(p)


func _drag_to(p: Vector2) -> void:
	if not _moved and p.distance_to(_press_pos) > TAP_SLOP:
		_moved = true
	if ship_mode:
		if _moved:
			_orbit(Vector2(-(p.x - _last_drag.x) * 0.008, (p.y - _last_drag.y) * 0.006))
		_last_drag = p
		return
	if not _moved or _grab == null:
		return
	var h: Variant = _ground_at(p)
	if h == null:
		return
	# Tutulan zemin noktasi parmagin altinda kalsin.
	target += (_grab as Vector3) - (h as Vector3)
	target.y = 0
	_clamp_target()
	_update_camera()


func _end_press(p: Vector2) -> void:
	var tapped := not _moved and not _press_on_ui
	_press_on_ui = false
	_grab = null
	_moved = false
	if not tapped:
		return
	if ship_mode:
		var part := _pick_part(p)
		if part < 0:
			var other := pick_ship(p)
			if not other.is_empty():
				ship_tapped.emit(other)
				return
		ship_part_tapped.emit(part)
		return
	if pick_slip != 0:
		ship_part_tapped.emit(_pick_in(_slip_ships.get(pick_slip, {}), p))
		return
	if not design:
		var other := pick_ship(p)
		if not other.is_empty():
			ship_tapped.emit(other)
			return
	var h: Variant = _ground_at(p)
	if h == null:
		return
	ground_tapped.emit(h)
	var cell := world_to_cell(h)
	if design:
		_hover.position = cell_to_world(cell) + Vector3(0, 0.04, 0)
		_hover.visible = true
	cell_tapped.emit(cell)


func _show_hover(p: Vector2) -> void:
	var h: Variant = _ground_at(p)
	if h == null:
		_hover.visible = false
		return
	_hover.position = cell_to_world(world_to_cell(h)) + Vector3(0, 0.04, 0)
	_hover.visible = true


func _zoom(f: float) -> void:
	if ship_mode:
		dist = clampf(dist * f, SHIP_DIST_MIN, SHIP_DIST_MAX)
	else:
		dist = clampf(dist * f, DIST_MIN, DIST_MAX)
	_update_camera()


func _turn(a: float) -> void:
	yaw = wrapf(yaw + a, -PI, PI)
	_update_camera()
	camera_turned.emit(yaw)


# ------------------------------------------------------------ gemi ekrani ---

func _build_space() -> void:
	_space_root = Node3D.new()
	_space_root.name = "BosUzay"
	_space_root.visible = false
	add_child(_space_root)
	# Kayan toz: gemi ekseni boyunca uzanan ince cizgiler. Gemi burnu -Z'ye
	# gider; toz +Z'ye akar. Kameraya yakin olan parlak, uzun ve hizli;
	# uzaktaki silik, kisa ve yavas.
	_dust = MultiMeshInstance3D.new()
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var streak := BoxMesh.new()
	streak.size = Vector3(0.1, 0.1, 1.0)
	mm.mesh = streak
	mm.instance_count = DUST_COUNT
	_dust.multimesh = mm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	_dust.material_override = m
	mm.custom_aabb = AABB(Vector3(-DUST_RADIUS, -DUST_RADIUS, -DUST_LENGTH) * 1.1,
		Vector3(DUST_RADIUS * 2.0, DUST_RADIUS * 2.0, DUST_LENGTH * 2.0) * 1.1)
	_dust.visible = false
	_space_root.add_child(_dust)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_dust_pts.resize(DUST_COUNT)
	for i in DUST_COUNT:
		# Gemiye carpmasin: eksenden en az 14 m uzakta.
		var r := lerpf(14.0, DUST_RADIUS, sqrt(rng.randf()))
		var a := rng.randf() * TAU
		_dust_pts[i] = Vector3(cos(a) * r, sin(a) * r, rng.randf_range(-DUST_LENGTH, DUST_LENGTH))

	_highlight = MeshInstance3D.new()
	_highlight.mesh = BoxMesh.new()
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.albedo_color = Color(1.0, 0.55, 0.15, 0.26)
	hm.no_depth_test = true
	hm.render_priority = 10
	hm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_highlight.material_override = hm
	_highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_highlight.visible = false
	add_child(_highlight)


## Gemi ekranina girer: istasyon kamerasi saklanir (cikinca geri gelir).
func enter_ship_mode() -> void:
	if ship_mode:
		return
	_station_cam = { "yaw": yaw, "pitch": pitch, "dist": dist, "target": target }
	ship_mode = true
	_follow = {}
	_highlight_part = -1
	# Gunes tarafindan, hafif yukaridan ve arkadan: gemi aydinlik gorunsun.
	yaw = -1.0
	pitch = 0.42
	_hover.visible = false


func exit_ship_mode() -> void:
	if not ship_mode:
		return
	ship_mode = false
	_follow = {}
	_set_space(false)
	_highlight.visible = false
	_highlight_part = -1
	_frame_dy = 0.0
	_frame_frac = 1.0
	yaw = float(_station_cam.get("yaw", 0.0))
	pitch = float(_station_cam.get("pitch", PITCH_VIEW))
	dist = float(_station_cam.get("dist", 95.0))
	target = _station_cam.get("target", Vector3.ZERO)
	_update_camera()
	camera_turned.emit(yaw)


## Kameranin kilitlenecegi gemi. spec:
##   { kind: "port", cell }   limandaki gemi (istasyon gorunur)
##   { kind: "slip", module } kizaktaki gemi
##   { kind: "space", design, moving, hatch } bos uzayda; moving: toz akar
## Gemi bulunamazsa false (kamera yerinde kalir).
func ship_focus(spec: Dictionary) -> bool:
	match String(spec.get("kind", "")):
		"port":
			var ps: Dictionary = _port_ships.get(spec["cell"], {})
			if ps.is_empty() or not is_instance_valid(ps["root"]) or not ps.has("design"):
				return false
			_set_space(false)
			_follow = { "root": ps["root"], "o": ps["o"], "design": ps["design"] }
		"hold":
			var hs: Dictionary = _hold_ships.get(int(spec["slot"]), {})
			if hs.is_empty() or not is_instance_valid(hs["root"]):
				return false
			_set_space(false)
			_follow = { "root": hs["root"], "o": hs["o"], "design": hs["design"] }
		"park":
			var pk: Dictionary = _park_ships.get(int(spec["ship"]), {})
			if pk.is_empty() or not is_instance_valid(pk["root"]):
				return false
			_set_space(false)
			_follow = { "root": pk["root"], "o": pk["o"], "design": pk["design"] }
		"slip":
			var ss: Dictionary = _slip_ships.get(int(spec["module"]), {})
			if ss.is_empty() or not is_instance_valid(ss["root"]):
				return false
			_set_space(false)
			_follow = ss
		"space":
			_set_space(true)
			_show_space_ship(spec["design"], bool(spec.get("moving", false)), float(spec.get("hatch", 0.0)),
				int(spec.get("ship", -1)))
			_show_space_rock(spec.get("rock", {}))
			_work_since = float(spec.get("since", 0))
			var work := String(spec.get("work", ""))
			if work != _space_work:
				_space_work = work
				_work_t = 0.0
			_follow = { "root": _space_ship, "o": _space_ship.get_meta("o"), "design": spec["design"] }
		_:
			return false
	return true


## Kilitli gemi ekrana sigsin.
func fit_ship() -> void:
	if _follow.is_empty():
		return
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for part in _follow["design"]:
		lo = lo.min(Vector2(int(part["x"]), int(part["y"])))
		hi = hi.max(Vector2(int(part["x"]) + int(part["w"]), int(part["y"]) + int(part["h"])))
	var extent := maxf(hi.x - lo.x, hi.y - lo.y) * ModuleArt.SHIP_CELL
	var view_h := 2.0 * tan(deg_to_rad(_camera.fov) * 0.5)
	dist = clampf(extent / (_frame_frac * view_h * 1.15) + 6.0, SHIP_DIST_MIN, SHIP_DIST_MAX)
	_update_camera()


## Arayuzun ekranda bos biraktigi dikey bant (mantiksal piksel): gemi onun
## ortasina gelir.
func set_ship_frame(top: float, bottom: float, screen_h: float) -> void:
	if screen_h <= 1.0 or bottom <= top:
		return
	_frame_dy = ((top + bottom) * 0.5 - screen_h * 0.5) / (screen_h * 0.5)
	_frame_frac = clampf((bottom - top) / screen_h, 0.25, 1.0)


## Secili parca (tasarim listesindeki sirasi), -1 = yok.
func set_part_highlight(index: int) -> void:
	_highlight_part = index


## Kilitli gemi bos uzayda mi (istasyon gizli).
func in_space() -> bool:
	return _space_root.visible


func _set_space(on: bool) -> void:
	var station := not on
	for n in [_modules_root, _links_root, _marks_root, _zones_root, _ships_root, _traffic, _workers]:
		(n as Node3D).visible = station
	if not _held.is_empty():
		# Sessiz yenileme: gorunen eski sahne, yenisi hazir olana dek gizli.
		for n in _held:
			(n as Node3D).visible = station
		for n in [_modules_root, _links_root, _marks_root]:
			n.visible = false
	_show_rock(station and _site == "nea")
	# Bos uzayda yildizlar kalir; Dunya cok uzakta, kucuk bir nokta.
	_earth_mat.set_shader_parameter("altitude", _earth_far(on))
	_earthshine.visible = station and _site == "leo"
	_space_root.visible = on
	if not on:
		_dust_on = false
		_dust.visible = false
		_reset_turn()
		_space_ship_id = -1


func _show_space_ship(design: Array, moving: bool, hatch: float, ship_id: int = -1) -> void:
	var key := str(design.hash())
	if ship_id != _space_ship_id:
		# Baska gemiye gecildi: kapaklar oynamaz, o geminin haliyle cizilir.
		_space_ship_id = ship_id
		_space_hatch = hatch
		if _space_ship != null and key == _space_key:
			set_hatches(_space_hinges, hatch)
	if key != _space_key or _space_ship == null:
		_space_key = key
		if _space_ship != null:
			_space_ship.queue_free()
		_space_ship = Node3D.new()
		_space_root.add_child(_space_ship)
		# Geminin ortasi orijine gelsin: kamera ve toz bulutu ona gore.
		var o := -_design_center(design)
		_space_ship.set_meta("o", o)
		_space_hatch = hatch
		_space_hinges = _fill_ship(_space_ship, o, design, Look.OK, hatch)
		_space_fx = { "flames": [], "puffs": [] }
		_add_thrusters(_space_ship, o, design, _space_fx)
		_reset_turn()
	_space_hatch_goal = hatch
	_dust_on = moving


func _ship_process(delta: float) -> void:
	var root: Node3D = null
	if not _follow.is_empty() and is_instance_valid(_follow["root"]):
		root = _follow["root"]
		var o: Vector3 = _follow["o"]
		target = root.global_transform * (_design_center(_follow["design"]) + o)
	_show_highlight(_follow)
	_update_camera()
	if _space_root.visible and _space_hatch != _space_hatch_goal:
		_space_hatch = move_toward(_space_hatch, _space_hatch_goal, delta / HATCH_SECONDS)
		set_hatches(_space_hinges, _space_hatch)
	_update_turn(delta)
	_update_dust(delta)
	if _space_rock != null and _space_rock.visible:
		_space_rock.rotate_y(delta * 0.015 * maxf(_traffic.time_scale, 0.0))
	if _space_root.visible and _space_ship != null:
		if _traffic.time_scale > 0.0:
			_work_t += delta
		_update_work()


## Inis araci dongusu oyun saatiyle (tick = dakika): iner, birkac saat
## yuzeyde kalir, doner; bir iki saat gemide bekleyip yeniden iner.
const LANDER_FLY := 20.0              ## gemiden yuzeye / geri (tick)
const LANDER_STAY := 180.0            ## yuzeyde kalis (tick)
const LANDER_DOCK := 90.0             ## gemide bekleyis (tick)


## Inis araci icin kaya kosesi: kameraya donuk, gemiden biraz yana.
func _rock_landing_vertex() -> int:
	var verts: PackedVector3Array = _space_rock.mesh.get_meta("verts")
	var c := _space_rock.global_position
	var want := (_camera.global_position - c).normalized().rotated(Vector3.UP, -0.45)
	var best := 0
	var best_dot := -2.0
	var b := _space_rock.global_transform.basis
	for i in range(0, verts.size(), 3):
		var d := (b * verts[i]).normalized().dot(want)
		if d > best_dot:
			best_dot = d
			best = i
	return best


## Hedefteki gemide suren is: guverte canagi tarar, isiklar yanip soner; inis
## araci kopup asteroide iner, bekler, doner. Is yoksa her sey yerinde.
func _update_work() -> void:
	var anim: Dictionary = _space_ship.get_meta("anim", {})
	if anim.is_empty():
		return
	var t := _work_t
	var deck := _space_work == "deck"
	for d in anim["dish"]:
		var n := d as Node3D
		n.rotation = Vector3(sin(t * 0.27) * 0.35, sin(t * 0.4) * 0.9, 0.0) if deck else Vector3.ZERO
	for l in anim["lights"]:
		var n := l as Node3D
		n.visible = not deck or fmod(t * float(n.get_meta("rate")) + float(n.get_meta("phase")), 1.0) < 0.5
	var rock_ok := _space_rock != null and _space_rock.visible
	for b in anim["landers"]:
		var n := b as Node3D
		var home: Vector3 = n.get_meta("home")
		var lamp := n.get_meta("lamp") as Node3D
		if _space_work != "lander" or not rock_ok:
			n.position = home
			n.basis = Basis.IDENTITY
			lamp.visible = true
			lamp.scale = Vector3.ONE
			continue
		var period := LANDER_FLY * 2.0 + LANDER_STAY + LANDER_DOCK
		var p := fposmod(_traffic.sim_now - _work_since, period)
		# Inis noktasi: kaya modelinin bir kosesi (kaya donerken arac da doner).
		# Her turun basinda kameraya bakan, geminin arkasinda kalmayan yuz secilir.
		var vi := int(n.get_meta("vert", -1))
		if vi < 0 or p > period - LANDER_DOCK:
			vi = _rock_landing_vertex()
			n.set_meta("vert", vi)
		var verts: PackedVector3Array = _space_rock.mesh.get_meta("verts")
		var v := verts[vi]
		var surf_g := _space_rock.to_global(v)
		var out_g := _space_rock.global_transform.basis * v.normalized()
		var surf := _space_ship.to_local(surf_g + out_g.normalized() * 1.2)
		var up := _space_ship.to_local(surf_g + out_g.normalized() * 10.0) - _space_ship.to_local(surf_g)
		var u := 0.0
		if p < LANDER_FLY:
			u = p / LANDER_FLY
		elif p < LANDER_FLY + LANDER_STAY:
			u = 1.0
		elif p < LANDER_FLY * 2.0 + LANDER_STAY:
			u = 1.0 - (p - LANDER_FLY - LANDER_STAY) / LANDER_FLY
		var e := u * u * (3.0 - 2.0 * u)
		n.position = home.lerp(surf, e)
		# Yuzeye yaklastikca ayaklari kayaya doner.
		var land := Basis(Quaternion(Vector3.UP, up.normalized()))
		n.basis = Basis.IDENTITY.slerp(land, clampf(e * 1.6, 0.0, 1.0))
		lamp.visible = fmod(t * 1.3, 1.0) < 0.5
		# Uzakta da secilsin: isaret isigi uzakliga gore buyur.
		var far := _camera.global_position.distance_to(n.global_position) * 0.0045 / 0.14
		lamp.scale = Vector3.ONE * lerpf(1.0, maxf(far, 1.0), e)


const TURN_ROT := 4.0                 ## donus: RCS ile 180 derece (sn, 1x)
const TURN_BURN := 7.0                ## sonra ana motor: hiz sifira iner, ters yone artar (sn, 1x)


## Arastirilan asteroit: rock = { id, kind (C/S/M), diameter (m) }; bos ise gizli.
## Kaya geminin altinda, boyu capiyla (gorsel olcekte sinirli).
func _show_space_rock(rock: Dictionary) -> void:
	if rock.is_empty():
		if _space_rock != null:
			_space_rock.visible = false
		return
	if _space_rock == null:
		_space_rock = MeshInstance3D.new()
		_space_rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_space_root.add_child(_space_rock)
	var id := String(rock.get("id", ""))
	if id != _rock_key:
		_rock_key = id
		if not _rock_meshes.has(id):
			_rock_meshes[id] = _make_rock_mesh(hash(id))
		_space_rock.mesh = _rock_meshes[id]
		if not _rock_mats.has(id):
			_rock_mats[id] = _rock_material(String(rock.get("kind", "C")), hash(id))
		_space_rock.material_override = _rock_mats[id]
		var r := clampf(float(rock.get("diameter", 300)) * 0.5, 70.0, 420.0)
		_space_rock.scale = Vector3.ONE * r
		# Kameranin baktigi yonde, geminin arkasinda ve biraz altinda.
		var fwd := -Vector3(sin(yaw), 0.0, cos(yaw))
		var side := Vector3(cos(yaw), 0.0, -sin(yaw))
		_space_rock.position = fwd * (r * 2.0 + 160.0) + side * (r * 0.8) + Vector3(0.0, -(r * 0.7 + 40.0), 0.0)
		_space_rock.rotation = Vector3(0.3, float(hash(id) % 628) * 0.01, 0.2)
	_space_rock.visible = true


const ROCK_KINDS := {
	"C": [Color(0.11, 0.1, 0.095), 0.0, 0.97],    # karbonlu: koyu, mat
	"S": [Color(0.42, 0.36, 0.29), 0.0, 0.9],     # tasli: kahve-gri
	"M": [Color(0.5, 0.5, 0.52), 0.55, 0.5],      # metalik: gri, parlak
}


func _rock_material(kind: String, seed_value: int) -> StandardMaterial3D:
	var k: Array = ROCK_KINDS.get(kind, ROCK_KINDS["C"])
	var m := StandardMaterial3D.new()
	m.albedo_color = k[0]
	m.metallic = k[1]
	m.roughness = k[2]
	m.albedo_texture = _noise_tex(seed_value % 1000, 4.0, 5)
	m.uv1_scale = Vector3(3, 2, 1)
	return m


## Yamru yumru kaya: kure, gurultuyle itilir, eksenlerde uzatilir. Dikiste
## kopma olmasin diye normaller ayni konumdaki koselerde birlestirilir.
func _make_rock_mesh(seed_value: int) -> ArrayMesh:
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 48
	sph.rings = 24
	var arr := sph.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.9
	n.fractal_octaves = 4
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var stretch := Vector3(rng.randf_range(1.0, 1.6), rng.randf_range(0.7, 1.0), rng.randf_range(0.75, 1.05))
	# Birkac krater: merkez yonu ve yaricap.
	var craters: Array = []
	for i in 6:
		craters.append([Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
			rng.randf_range(0.15, 0.4)])
	for i in verts.size():
		var d := verts[i].normalized()
		var h := 1.0 + 0.28 * n.get_noise_3dv(d * 1.7)
		for c in craters:
			var a := d.distance_to(c[0])
			var cr: float = c[1]
			if a < cr:
				var t := a / cr
				h -= 0.07 * (1.0 - t * t) - 0.02 * maxf(0.0, t - 0.7) / 0.3
		verts[i] = d * h * stretch
	var sums := {}
	for t in range(0, idx.size(), 3):
		var a := verts[idx[t]]
		var b := verts[idx[t + 1]]
		var c := verts[idx[t + 2]]
		var fn := (b - a).cross(c - a)
		for k in 3:
			var key := Vector3i((verts[idx[t + k]] * 4096.0).round())
			sums[key] = (sums.get(key, Vector3.ZERO) as Vector3) + fn
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in verts.size():
		var nn: Vector3 = sums.get(Vector3i((verts[i] * 4096.0).round()), Vector3.UP)
		normals[i] = nn.normalized()
	# SphereMesh ucgenleri disa bakar; normal yonu ona gore duzeltilir.
	for i in verts.size():
		if normals[i].dot(verts[i]) < 0.0:
			normals[i] = -normals[i]
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TANGENT] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.set_meta("verts", verts)
	return mesh


## Yoldaki gemi geri cagrildi: donus manevrasini bastan oynat.
func play_turn() -> void:
	_turn_t = 0.0


func turning() -> bool:
	return _turn_t >= 0.0 and _turn_t < TURN_ROT + TURN_BURN


func _reset_turn() -> void:
	_turn_t = -1.0
	_dust_v = 1.0
	if _space_ship != null:
		_space_ship.basis = Basis()
	if not _space_fx.is_empty():
		_drive_fx(_space_fx, 0.0, false)


## Donus: once gemi suruklenmeye devam ederken RCS ile doner (toz ayni yone
## akar), sonra motor yanar: hiz sifira iner ve gemi geldigi yone hizlanir.
func _update_turn(delta: float) -> void:
	if _turn_t < 0.0 or _space_ship == null or not _space_root.visible:
		return
	_turn_t += delta * maxf(_traffic.time_scale, 0.0)
	var k := clampf(_turn_t / TURN_ROT, 0.0, 1.0)
	_space_ship.basis = Basis(Vector3.UP, PI * k * k * (3.0 - 2.0 * k))
	var b := clampf((_turn_t - TURN_ROT) / TURN_BURN, 0.0, 1.0)
	_dust_v = 1.0 - 2.0 * b
	var thrust := 0.0
	if b > 0.0 and b < 1.0:
		thrust = clampf(b / 0.08, 0.0, 1.0) * clampf((1.0 - b) / 0.08, 0.0, 1.0)
	var rcs := k > 0.0 and (k < 0.25 or (k > 0.75 and k < 1.0))
	_drive_fx(_space_fx, thrust, rcs)


## Motor alevleri ve RCS puskurmeleri (thrust 0..1).
func _drive_fx(fx: Dictionary, thrust: float, rcs: bool) -> void:
	var clock := anim_clock
	var i := 0
	for f in fx.get("flames", []):
		var fl := f as MeshInstance3D
		fl.visible = thrust > 0.01
		if fl.visible:
			var length := lerpf(2.0, 11.0, thrust) * (1.0 + 0.12 * sin(clock * 37.0 + i * 1.7))
			fl.scale = Vector3(3.0, 3.0, length)
			fl.position.z = float(fl.get_meta("mouth")) + length * 0.5
		i += 1
	i = 0
	for q in fx.get("puffs", []):
		var pm := q as MeshInstance3D
		var on := rcs and fposmod(clock * 6.0 + i * 0.37, 1.0) < 0.45
		pm.visible = on
		if on:
			pm.scale = (pm.get_meta("shape") as Vector3) * (0.75 + 0.5 * fposmod(clock * 17.0 + i, 1.0))
		i += 1


## Tozun bu karesi: konumlar ilerler, renk ve boy kameraya uzakliga gore.
func _update_dust(delta: float) -> void:
	var on := _dust_on and _space_root.visible
	_dust.visible = on
	if not on:
		return
	var ts := maxf(_traffic.time_scale, 0.0)
	var cam := _space_root.global_transform.affine_inverse() * _camera.global_position
	var far := dist * 1.6 + 40.0
	var buf := PackedFloat32Array()
	buf.resize(DUST_COUNT * 16)
	var span := DUST_LENGTH * 2.0
	for i in DUST_COUNT:
		var p := _dust_pts[i]
		var d := p.distance_to(cam)
		var near := 1.0 - clampf((d - 5.0) / far, 0.0, 1.0)
		near = near * near
		p.z += DUST_SPEED * lerpf(0.35, 1.0, near) * ts * delta * _dust_v
		if p.z > DUST_LENGTH:
			p.z -= span
		elif p.z < -DUST_LENGTH:
			p.z += span
		_dust_pts[i] = p
		var length := lerpf(0.8, 9.0, near) * clampf(ts, 0.12, 2.0) * maxf(absf(_dust_v), 0.1)
		var thick := lerpf(1.0, 3.2, near)
		# Bulutun uclarinda ve kameranin dibinde yumusakca belirip kaybolsun.
		var edge := clampf((DUST_LENGTH - absf(p.z)) / 25.0, 0.0, 1.0) * clampf((d - 4.0) / 6.0, 0.0, 1.0)
		var alpha := lerpf(0.12, 1.0, near) * edge
		var k := i * 16
		buf[k] = thick
		buf[k + 3] = p.x
		buf[k + 5] = thick
		buf[k + 7] = p.y
		buf[k + 10] = length
		buf[k + 11] = p.z
		buf[k + 12] = lerpf(0.55, 0.95, near)
		buf[k + 13] = lerpf(0.62, 0.97, near)
		buf[k + 14] = 1.0
		buf[k + 15] = alpha
	_dust.multimesh.buffer = buf


func _orbit(d: Vector2) -> void:
	yaw = wrapf(yaw + d.x, -PI, PI)
	pitch = clampf(pitch + d.y, -SHIP_PITCH_MAX, SHIP_PITCH_MAX)
	_update_camera()
	camera_turned.emit(yaw)


## Parcanin secim kutusu (gemi koku cercevesinde).
func _part_box(part: Dictionary, o: Vector3) -> AABB:
	var sc := ModuleArt.SHIP_CELL
	var w := int(part["w"])
	var h := int(part["h"])
	var hh := clampf(maxf(w, h) * sc * 0.5, 1.4, 3.0)
	return AABB(o + Vector3(int(part["x"]) * sc, ModuleArt.AXIS - hh, int(part["y"]) * sc),
		Vector3(w * sc, hh * 2.0, h * sc))


## Ekrandaki noktanin altindaki gemi (kameraya en yakin; kilitli gemi haric):
## kimlik sozlugu, yoksa {}. Kutu: gorunen parcalarin birlesik siniri.
func pick_ship(p: Vector2) -> Dictionary:
	var ro := _camera.project_ray_origin(p)
	var rd := _camera.project_ray_normal(p)
	var nodes: Array = []
	for s in _traffic._ships:
		nodes.append(s.node)
	for c in _ships_root.get_children():
		nodes.append(c)
	var skip: Node3D = _follow.get("root") if ship_mode else null
	var best := {}
	var best_d := INF
	for n in nodes:
		var node := n as Node3D
		if node == null or not is_instance_valid(node) or node == skip or not node.is_visible_in_tree() \
				or not node.has_meta("info") or (node.get_meta("info") as Dictionary).is_empty():
			continue
		var box: Variant = _world_box(node)
		if box == null:
			continue
		var hit: Variant = (box as AABB).grow(1.0).intersects_ray(ro, rd)
		if hit == null:
			continue
		var d := ro.distance_to(hit as Vector3)
		if d < best_d:
			best_d = d
			best = node.get_meta("info")
	return best


## Dugumun gorunen orgu parcalarinin dunya sinir kutusu; yoksa null.
func _world_box(node: Node3D) -> Variant:
	var box: Variant = null
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if not mi.visible or mi.mesh == null:
			continue
		var b := mi.global_transform * mi.get_aabb()
		box = b if box == null else (box as AABB).merge(b)
	return box


## Ekrandaki noktanin altindaki parca (kameraya en yakin), yoksa -1.
func _pick_part(p: Vector2) -> int:
	return _pick_in(_follow, p)


## Secili parcanin cercevesi: gemi girdisi {root, o, design}; bossa gizli.
func _show_highlight(entry: Dictionary) -> void:
	if entry.is_empty() or not is_instance_valid(entry["root"]):
		_highlight.visible = false
		return
	var design: Array = entry["design"]
	if _highlight_part < 0 or _highlight_part >= design.size():
		_highlight.visible = false
		return
	var box := _part_box(design[_highlight_part], entry["o"]).grow(0.2)
	_highlight.global_transform = (entry["root"] as Node3D).global_transform * Transform3D(Basis.from_scale(box.size), box.get_center())
	_highlight.visible = true


## Gemi girdisinde ekrandaki noktanin altindaki parca (kameraya en yakin), yoksa -1.
func _pick_in(entry: Dictionary, p: Vector2) -> int:
	if entry.is_empty() or not is_instance_valid(entry["root"]):
		return -1
	var inv := (entry["root"] as Node3D).global_transform.affine_inverse()
	var ro := inv * _camera.project_ray_origin(p)
	var rd := (inv.basis * _camera.project_ray_normal(p)).normalized()
	var design: Array = entry["design"]
	var best := -1
	var best_d := INF
	for i in design.size():
		var hit: Variant = _part_box(design[i], entry["o"]).intersects_ray(ro, rd)
		if hit == null:
			continue
		var d := ro.distance_to(hit as Vector3)
		if d < best_d:
			best_d = d
			best = i
	return best


## Kilitli geminin parcasinin ekrandaki yeri (testler icin; yoksa null).
func part_screen_pos(index: int) -> Variant:
	var entry: Dictionary = _follow if ship_mode else _slip_ships.get(pick_slip, {})
	if entry.is_empty() or not is_instance_valid(entry["root"]):
		return null
	var design: Array = entry["design"]
	if index < 0 or index >= design.size():
		return null
	var c := (entry["root"] as Node3D).global_transform * _part_box(design[index], entry["o"]).get_center()
	if _camera.is_position_behind(c):
		return null
	return _camera.unproject_position(c)
