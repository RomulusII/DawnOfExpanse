class_name ModuleArt
extends RefCounted
## [3] 3D modul gorselleri — gercek donanima benzeyen, tamamen prosedurel.
##
## Tarayici prototipinin (prototypes/web/yorunge-ussu-3d.html) Godot karsiligi.
## Her modul ilkel govdelerden (silindir, kure, kutu, simit) kurulur ve sonra
## MALZEME BASINA TEK YUZEYE birlestirilir: bir modul 4-6 cizim cagrisi demektir,
## parca sayisi kadar degil. Prototipte bu birlestirme cizim cagrisini 962'den
## 152'ye indirmisti; telefonda 30+ fps hedefi buna dayanir.
##
## Agler def_id basina BIR KEZ uretilip onbellege alinir. Ayni tipten on modul
## ayni ArrayMesh'i paylasir.
##
## Birimler: 1 birim = 1 metre. Izgara hucresi CELL metre; modul ekseni zeminden
## AXIS metre yukarida durur.

const CELL := 10.0
const AXIS := 2.4
## Gunes yonu (isiga dogru). Panel ve radyatorler buna gore yonelir.
const SUN_DIR := Vector3(-0.55, 0.62, 0.56)

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _prims: Dictionary = {}
static var _link_meshes: Dictionary = {}

## Olcum: bir ag ILK KEZ uretildiginde (onbellekte yokken) cagrilir: (ad, ms).
## Sure Kit'in kurulusundan commit'in sonuna: ilkel govdeler, birlestirme ve
## ekran kartina yukleme cagrisi dahil; ilk cizimdeki maliyet (tampon yukleme,
## shader) haric — o karenin render_cpu'sunda gorunur. Bos ise olcum yok.
static var on_build: Callable


# ---------------------------------------------------------------- malzemeler ---

static func mat(name: String) -> Material:
	if _mats.is_empty():
		_build_materials()
	return _mats[name]


static func _std(color: Color, rough: float, metal: float, tex: Texture2D = null,
		uv_scale := Vector3.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	# Dokusuz malzeme de 1x1 beyaz doku alir: renk x beyaz = renk, gorunum ayni.
	# Boylece dokulu ve dokusuz malzeme AYNI shader'i paylasir. Web'de shader'lar
	# ilk cizimde ana is parcaciginda derlenir; her ayri shader acilista telefonda
	# saniyeler demek (2026-12-05 olcumu: modul shader'lari acilis donmasinin ~%85'i).
	m.albedo_texture = tex if tex != null else _white_tex()
	# Parlama da HEP acik, gucu 0 (siyah): gorunum ayni. Gece pencere ve serit
	# yalniz GUCU degistirir (BaseView._apply_daylight). Ozelligi acip kapamak
	# yeni bir shader demektir: 6 program derlenir (telefonda ~0,9 sn donma) ve
	# gunduz donunce shader silindigi icin HER gece basinda yeniden derlenir
	# (2026-12-28 olcumu). Hepsinde acik ki isikli malzemeler tek shader'da kalsin.
	m.emission_enabled = true
	m.emission = Color.BLACK
	m.emission_energy_multiplier = 0.0
	m.uv1_scale = uv_scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static var _white: ImageTexture

static func _white_tex() -> ImageTexture:
	if _white == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	return _white


static func _glow(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	return m


static func _build_materials() -> void:
	_mats["hull"] = _std(Color.WHITE, 0.55, 0.05, _panel_tex(), Vector3(2, 1, 1))
	_mats["fabric"] = _std(Color(0.95, 0.93, 0.87), 0.92, 0.0, _fabric_tex(), Vector3(4, 2, 1))
	_mats["gold"] = _std(Color(0.85, 0.64, 0.29), 0.33, 1.0)
	_mats["silver"] = _std(Color(0.83, 0.84, 0.87), 0.28, 1.0)
	_mats["truss"] = _std(Color(0.6, 0.63, 0.66), 0.42, 0.85)
	_mats["dark"] = _std(Color(0.16, 0.18, 0.2), 0.55, 0.6)
	_mats["steel"] = _std(Color(0.72, 0.74, 0.76), 0.25, 0.9)
	_mats["solar"] = _std(Color.WHITE, 0.22, 0.55, _solar_tex())
	_mats["back"] = _std(Color(0.85, 0.83, 0.77), 0.7, 0.2)
	_mats["rad"] = _std(Color.WHITE, 0.38, 0.05, _rad_tex(), Vector3(2, 1, 1))
	_mats["win"] = _std(Color(0.02, 0.03, 0.06), 0.06, 0.9)
	# Isikli serit: gunduz koyu gri bant, gece soguk beyaz yanar (BaseView._apply_daylight).
	_mats["strip"] = _std(Color(0.22, 0.24, 0.27), 0.5, 0.4)
	_mats["orange"] = _std(Color(0.82, 0.42, 0.16), 0.75, 0.0)
	_mats["bell"] = _std(Color(0.29, 0.27, 0.27), 0.35, 0.9)
	_mats["dish"] = _std(Color(0.94, 0.94, 0.92), 0.45, 0.1)
	_mats["blue"] = _std(Color(0.18, 0.44, 0.84), 0.5, 0.0)
	# Gemi govdesinin ic yuzu ve sinif serit renkleri (docs/11 §2.4).
	_mats["inner"] = _std(Color(0.48, 0.5, 0.53), 0.75, 0.3)
	for acc in SHIP_ACCENTS.keys():
		_mats[acc] = _std(SHIP_ACCENTS[acc], 0.5, 0.1)
	# Siginagin regolit torbalari: mat, toz rengi, dokuma dokulu.
	_mats["regolith"] = _std(Color(0.5, 0.45, 0.4), 0.97, 0.0, _fabric_tex(), Vector3(6, 3, 1))
	_mats["red"] = _glow(Color(1.0, 0.23, 0.19))
	_mats["green"] = _glow(Color(0.2, 1.0, 0.42))
	_mats["lamp"] = _glow(Color(1.0, 0.95, 0.78))
	# Gemi motor alevi ve RCS puskurmesi: isiksiz, ayni glow shader'i.
	_mats["flame"] = _glow(Color(0.62, 0.8, 1.0))
	_mats["puff"] = _glow(Color(0.92, 0.95, 1.0))
	for k in ["solar", "rad", "dish", "bell"]:
		(_mats[k] as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED


## Taslak/sokum/insaat hayaletleri. Golge atmaz, derinlik yazmaz.
static func ghost_material(color: Color, emission: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_BACK
	m.no_depth_test = false
	m.disable_receive_shadows = true
	m.emission_enabled = emission != Color.BLACK
	m.emission = emission
	return m


# ------------------------------------------------------------- dokular ---

static func _tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _panel_tex() -> Texture2D:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color8(236, 235, 230))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for _i in 14:
		var c := rng.randf() * 0.05
		img.fill_rect(Rect2i(rng.randi_range(0, 7) * 32, rng.randi_range(0, 7) * 32,
			32 * rng.randi_range(1, 2), 32), Color(1.0 - c * 3.0, 1.0 - c * 3.0, 1.0 - c * 3.0) * Color8(236, 235, 230))
	var line := Color8(185, 184, 178)
	for i in 9:
		var p := mini(i * 32, n - 1)
		img.fill_rect(Rect2i(p, 0, 1, n), line)
		img.fill_rect(Rect2i(0, p, n, 1), line)
	var rivet := Color8(167, 166, 160)
	for x in 8:
		for y in 8:
			for o in [Vector2i(3, 3), Vector2i(28, 3), Vector2i(3, 28), Vector2i(28, 28)]:
				img.set_pixel(x * 32 + o.x, y * 32 + o.y, rivet)
	return _tex(img)


static func _fabric_tex() -> Texture2D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color8(239, 234, 219))
	var seam := Color8(205, 198, 182)
	for i in range(0, n, 16):
		img.fill_rect(Rect2i(i, 0, 1, n), seam)
		img.fill_rect(Rect2i(0, i, n, 1), seam)
	return _tex(img)


static func _solar_tex() -> Texture2D:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color8(201, 204, 210))
	var cw := w / 4
	var ch := h / 8
	for x in 4:
		for y in 8:
			for yy in range(2, ch - 2):
				var t := float(yy) / ch
				img.fill_rect(Rect2i(x * cw + 2, y * ch + yy, cw - 4, 1),
					Color8(11, 29, 70).lerp(Color8(19, 47, 110), t))
			for k in range(1, 4):
				img.fill_rect(Rect2i(x * cw + 2, y * ch + k * ch / 4, cw - 4, 1), Color8(70, 84, 120))
	return _tex(img)


static func _rad_tex() -> Texture2D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color8(243, 243, 240))
	for x in range(0, n, 8):
		img.fill_rect(Rect2i(x, 0, 2, n), Color8(211, 213, 214))
	img.fill_rect(Rect2i(0, 0, n, 3), Color8(196, 198, 200))
	img.fill_rect(Rect2i(0, n - 3, n, 3), Color8(196, 198, 200))
	return _tex(img)


# ------------------------------------------------------------ ilkel govdeler ---

static func _cyl(r: float, h: float, seg := 20, r_top := -1.0) -> Mesh:
	var key := "c%.2f/%.2f/%.2f/%d" % [r, h, r_top, seg]
	if not _prims.has(key):
		var m := CylinderMesh.new()
		m.bottom_radius = r
		m.top_radius = r if r_top < 0.0 else r_top
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		_prims[key] = m
	return _prims[key]


static func _sphere(r: float, seg := 20, hemi := false) -> Mesh:
	var key := "s%.2f/%d/%d" % [r, seg, int(hemi)]
	if not _prims.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0 if not hemi else r
		m.is_hemisphere = hemi
		m.radial_segments = seg
		m.rings = maxi(seg / 2, 4)
		_prims[key] = m
	return _prims[key]


static func _box(size: Vector3) -> Mesh:
	var key := "b%.3f/%.3f/%.3f" % [size.x, size.y, size.z]
	if not _prims.has(key):
		var m := BoxMesh.new()
		m.size = size
		_prims[key] = m
	return _prims[key]


static func _torus(r: float, tube: float, seg := 24) -> Mesh:
	var key := "t%.2f/%.2f/%d" % [r, tube, seg]
	if not _prims.has(key):
		var m := TorusMesh.new()
		m.inner_radius = r - tube
		m.outer_radius = r + tube
		m.rings = seg
		m.ring_segments = 6
		_prims[key] = m
	return _prims[key]


static func _capsule(r: float, h: float, seg := 20) -> Mesh:
	var key := "k%.2f/%.2f/%d" % [r, h, seg]
	if not _prims.has(key):
		var m := CapsuleMesh.new()
		m.radius = r
		m.height = h
		m.radial_segments = seg
		m.rings = 4
		_prims[key] = m
	return _prims[key]


## Z eksenli silindir govdeye (yaricap r) pencere: phi dikeyden aci (+x yonu pozitif).
static func _porthole(k: Kit, r: float, phi: float, z: float, size := 0.26) -> void:
	k.add(_cyl(size, 0.12, 14), "win", Vector3(r * sin(phi), AXIS + r * cos(phi), z), Vector3(0, 0, -phi))


## Z eksenli govdeyi saran isikli serit halkasi.
static func _strip_ring(k: Kit, r: float, z: float) -> void:
	k.add(_torus(r + 0.02, 0.07, 32), "strip", Vector3(0, AXIS, z), Vector3(PI / 2, 0, 0))


## Kutu yuzune pencere dizisi: merkez c, yuzun normali n (x ya da z), n adet, aralik step.
static func _window_row(k: Kit, c: Vector3, n_axis: String, count: int, step: float, size := Vector2(0.45, 0.3)) -> void:
	for i in count:
		var off := (i - (count - 1) * 0.5) * step
		if n_axis == "z":
			k.add(_box(Vector3(size.x, size.y, 0.08)), "win", c + Vector3(off, 0, 0))
		else:
			k.add(_box(Vector3(0.08, size.y, size.x)), "win", c + Vector3(0, 0, off))


# ------------------------------------------------------ bellekteki kopya ---

## Bir agin kose dizilerini bellekte tutan, cizilmeyen ag. SurfaceTool'a
## (append_from, create_from) gercek agin yerine bu verilir: diziler ekran
## kartindan geri okunmaz. Web'de (WebGL) her geri okuma tarayiciyi ekran
## kartini beklemeye zorlar; telefonda yeni bir gemi modeli kurulurken
## yuzlercesi ust uste binip oyunu ~1 sn donduruyordu.
class CpuMesh extends Mesh:
	var surfaces: Array = []       ## yuzey basina Mesh.ARRAY_MAX'lik dizi

	func _get_surface_count() -> int:
		return surfaces.size()

	func _surface_get_arrays(index: int) -> Array:
		return surfaces[index]

	func _surface_get_primitive_type(_index: int) -> int:
		return Mesh.PRIMITIVE_TRIANGLES

	func _surface_get_array_len(index: int) -> int:
		return (surfaces[index][Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

	func _surface_get_array_index_len(index: int) -> int:
		var ix: Variant = surfaces[index][Mesh.ARRAY_INDEX]
		return 0 if ix == null else (ix as PackedInt32Array).size()

	func _surface_get_format(_index: int) -> int:
		return 0

	func _surface_get_blend_shape_arrays(_index: int) -> Array[Array]:
		return []

	func _surface_get_lods(_index: int) -> Dictionary:
		return {}

	func _surface_get_material(_index: int) -> Material:
		return null

	func _get_blend_shape_count() -> int:
		return 0

	func _get_aabb() -> AABB:
		return AABB()


const CPU_META := &"cpu"
## Ekran kartindan geri okunan ag sayisi (test): ilkel govdeler ve — hic
## olmamasi gereken — kopyasiz kurulmus aglar.
static var readbacks_prim := 0
static var readbacks_built := 0


## Agin bellekteki kopyasi. Kit'in kurdugu aglar kopyalariyla dogar (commit);
## motorun ilkel govdeleri (kutu, silindir...) ilk istendiginde BIR KEZ ekran
## kartindan okunur, kopya agin ustunde saklanir.
static func cpu_of(mesh: Mesh) -> Mesh:
	if mesh is CpuMesh:
		return mesh
	if mesh.has_meta(CPU_META):
		return mesh.get_meta(CPU_META)
	if mesh is PrimitiveMesh:
		readbacks_prim += 1
	else:
		readbacks_built += 1
	var c := CpuMesh.new()
	for i in mesh.get_surface_count():
		c.surfaces.append(mesh.surface_get_arrays(i))
	mesh.set_meta(CPU_META, c)
	return c


## Yalniz baska aglara katilacak ara parca (cizilmez): ekran kartina hic gitmez.
static func _piece(st: SurfaceTool) -> Mesh:
	var c := CpuMesh.new()
	c.surfaces = [st.commit_to_arrays()]
	return c


# ------------------------------------------------------------- birlestirici ---

## Parcalari malzeme basina toplayan kucuk yardimci.
class Kit extends RefCounted:
	var tools: Dictionary = {}     ## malzeme adi -> SurfaceTool
	var tag := ""                  ## olcumdeki ad (ModuleArt.on_build)
	var t0 := Time.get_ticks_usec()

	func _init(tag_ := "") -> void:
		tag = tag_

	func add(mesh: Mesh, mat_name: String, pos := Vector3.ZERO, rot := Vector3.ZERO,
			basis_override: Variant = null) -> void:
		var b: Basis = basis_override if basis_override != null else Basis.from_euler(rot)
		add_xf(mesh, mat_name, Transform3D(b, pos))

	func add_xf(mesh: Mesh, mat_name: String, xf: Transform3D) -> void:
		var st: SurfaceTool = tools.get(mat_name)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[mat_name] = st
		st.append_from(ModuleArt.cpu_of(mesh), 0, xf)

	## a'dan b'ye t kalinliginda kare kesitli kiris.
	func beam(a: Vector3, b: Vector3, t: float, mat_name := "truss") -> void:
		var d := b - a
		var length := d.length()
		if length < 0.001:
			return
		var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
		var basis := Basis.looking_at(d / length, up)
		add_xf(ModuleArt._box(Vector3(t, t, length)), mat_name, Transform3D(basis, (a + b) * 0.5))

	## Dort boylamasli ve capraz cubuklu kafes (truss) — ISS'in omurgasi gibi.
	func truss(a: Vector3, b: Vector3, w: float, t := 0.09, mat_name := "truss") -> void:
		var d := b - a
		var length := d.length()
		var dir := d / length
		var up := Vector3.RIGHT if absf(dir.y) > 0.9 else Vector3.UP
		var s1 := dir.cross(up).normalized() * (w * 0.5)
		var s2 := dir.cross(s1).normalized() * (w * 0.5)
		var cs := [s1 + s2, s1 - s2, -s1 - s2, -s1 + s2]
		for c in cs:
			beam(a + c, b + c, t, mat_name)
		var bays := maxi(1, roundi(length / w))
		for i in bays:
			var p0 := a + dir * (length * i / bays)
			var p1 := a + dir * (length * (i + 1) / bays)
			for k in 4:
				var c0: Vector3 = cs[k]
				var c1: Vector3 = cs[(k + 1) % 4]
				if i % 2 == 0:
					beam(p0 + c1, p1 + c0, t * 0.6, mat_name)
				else:
					beam(p0 + c0, p1 + c1, t * 0.6, mat_name)

	## Ag, bellekteki kopyasiyla birlikte (cpu_of): sonradan baska bir aga
	## katilirken (istasyon, gemi) ekran kartindan geri okunmaz.
	func commit() -> ArrayMesh:
		var out := ArrayMesh.new()
		var cpu := CpuMesh.new()
		var names: Array = tools.keys()
		names.sort()
		for n in names:
			var arr: Array = (tools[n] as SurfaceTool).commit_to_arrays()
			var verts: Variant = arr[Mesh.ARRAY_VERTEX]
			if verts == null or (verts as PackedVector3Array).is_empty():
				continue
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, ModuleArt.mat(n))
			cpu.surfaces.append(arr)
		out.set_meta(ModuleArt.CPU_META, cpu)
		if ModuleArt.on_build.is_valid():
			ModuleArt.on_build.call(tag, (Time.get_ticks_usec() - t0) / 1000.0)
		return out


# ------------------------------------------------------------- modul agi ---

## def_id icin onbellekteki agi dondurur; tanimadigi tip icin genel bir kutu.
static func mesh_for(art_id: String) -> ArrayMesh:
	if not _meshes.has(art_id):
		var k := Kit.new(art_id)
		# "<taban>@big": cok hucreli buyuk boy (docs/15). Baglanti agizlari
		# modelde degil, kenar hucrelerine hizali tunellerdedir.
		# "<taban>@mast": gunes paneli kanatsiz (kanatlar ayri, gunesi izler).
		_mast = art_id.ends_with("@mast")
		var def_id := art_id.trim_suffix("@mast").trim_suffix("@big")
		_big = art_id.trim_suffix("@mast").ends_with("@big")
		match def_id:
			"control": _control(k)
			"docking": _docking(k)
			"truss": _truss_node(k)
			"corridor": _corridor(k)
			"warehouse": _warehouse(k)
			"solar": _solar(k)
			"solar_wing": _solar_wing(k, Transform3D())
			"battery": _battery(k)
			"radiator": _radiator(k)
			"tank_water": _water_tank(k)
			"tank_gas": _gas_tank(k)
			"tank_cryo": _cryo_tank(k)
			"electrolyzer": _electrolyzer(k)
			"propellant_plant": _propellant_plant(k)
			"o2_vent": _vent(k)
			"o2_transfer": _o2_transfer(k)
			"thruster": _thruster(k)
			"fuel_depot": _fuel_arm(k)
			"tug": _tug(k)
			"assembler": _assembler(k)
			"slipway": _slipway(k)
			"ship_port": _ship_port(k)
			# Asteroit hatti (docs/10): kendi agi gelene kadar yakin akrabasinin agi.
			"anchor": _anchor(k)
			"outpost_control": _control(k)
			"regolith_silo", "carbon_silo", "metal_silo": _warehouse(k)
			"refinery": _electrolyzer(k)
			"regolith_digger": _digger(k)
			"methane_plant": _propellant_plant(k)
			"composite_shop", "foundry", "machine_shop", "electronics_fab": _assembler(k)
			# Gunes Kusagi (docs/05): guc ussu.
			"belt_core": _belt_core(k)
			"sps_array": _sps_array(k)
			"sps_beam": _sps_beam(k)
			"rectenna": _rectenna(k)
			"metal_refinery", "pgm_refinery", "ree_refinery": _electrolyzer(k)
			# Isgucu (docs/12)
			"habitat": _habitat(k)
			"shelter": _shelter(k)
			"robot_station": _robot_station(k)
			# Bilim (docs/14)
			"rd_core": _rd_core(k)
			"lab_materials", "lab_process", "lab_fluids", "lab_bio": _lab(k, def_id)
			"lab_power", "lab_propulsion", "observatory", "exposure_platform": _platform_lab(k, def_id)
			_: _generic(k)
		_big = false
		_meshes[art_id] = k.commit()
	return _meshes[art_id]


static var _big := false
static var _mast := false            ## mesh_for: gunes paneli kanatsiz


## Tunelin buyuk modulun icine dondugu dirsek (basincli) ya da kafes dugumu.
static func link_joint_mesh(pressurized: bool) -> ArrayMesh:
	var key := "jp" if pressurized else "jt"
	if not _link_meshes.has(key):
		var k := Kit.new("link:" + key)
		if pressurized:
			k.add(_sphere(1.15, 16), "hull", Vector3(0, AXIS, 0))
		else:
			k.add(_box(Vector3(1.4, 1.4, 1.4)), "steel", Vector3(0, AXIS + 0.35, 0))
		_link_meshes[key] = k.commit()
	return _link_meshes[key]


const _HX := Vector3(0, 0, PI / 2)   ## Y eksenli silindiri X eksenine yatirir
const _HZ := Vector3(PI / 2, 0, 0)   ## Y eksenli silindiri Z eksenine yatirir


static func _control(k: Kit) -> void:
	# Baglanti dugumu: dort yone kapili silindirik govde, iki ucu kubbeli.
	k.add(_cyl(1.95, 4.2, 28), "hull", Vector3(0, AXIS, 0), _HZ)
	k.add(_sphere(1.95, 24, true), "hull", Vector3(0, AXIS, 2.1), Vector3(PI / 2, 0, 0))
	k.add(_sphere(1.95, 24, true), "hull", Vector3(0, AXIS, -2.1), Vector3(-PI / 2, 0, 0))
	for s in [-1.0, 1.0]:
		k.add(_cyl(1.05, 1.4, 20), "hull", Vector3(s * 2.4, AXIS, 0), _HX)
		k.add(_torus(1.08, 0.12), "steel", Vector3(s * 3.1, AXIS, 0), Vector3(0, 0, PI / 2))
		k.add(_torus(1.08, 0.12), "steel", Vector3(0, AXIS, s * 3.35), Vector3(PI / 2, 0, 0))
	for x in [-1.0, 1.0]:
		k.add(_cyl(0.32, 0.12, 16), "win", Vector3(x, AXIS + 1.6, 1.2), Vector3(-0.4, 0, 0))
	for phi in [-0.9, 0.9]:
		for z in [-1.4, 1.4]:
			_porthole(k, 1.95, phi, z, 0.24)
	for z in [-0.7, 0.7]:
		_strip_ring(k, 1.95, z)
	k.add(_cyl(0.7, 0.5, 16), "steel", Vector3(0, AXIS + 2.0, 0))
	k.add(_sphere(0.09, 8), "green", Vector3(1.5, AXIS + 1.3, 0))
	# Iletisim direkleri: kontrol modulu ussun aviyonik merkezidir.
	k.truss(Vector3(-1.2, AXIS + 1.5, -1.0), Vector3(-1.2, AXIS + 4.2, -1.0), 0.5, 0.05)
	k.add(_cyl(0.9, 0.1, 20, 0.3), "dish", Vector3(-1.2, AXIS + 4.6, -1.0), Vector3(0.6, 0, 0))


## Dok agzinin modul eksenine (AXIS) dikey uzakligi: ust ve alt agiz.
const DOCK_FACE := 2.3


static func _docking(k: Kit) -> void:
	# Kenetlenme limani (Harmony benzeri dugum): dort yana kapili govde, ustte
	# (zenit) ve altta (nadir) birer kenetlenme agzi. Gemiler istasyon
	# duzlemine dik gelir; boylece hicbir module carpmazlar. Kargo araci
	# modelin parcasi degil: ShipTraffic getirir, yanastirir ve gonderir.
	k.add(_cyl(1.6, 3.0, 24), "hull", Vector3(0, AXIS, 0), _HZ)
	for z in [-1.2, 1.2]:
		_strip_ring(k, 1.6, z)
	for s in [-1.0, 1.0]:
		k.add(_sphere(1.6, 24, true), "hull", Vector3(0, AXIS, s * 1.5), Vector3(s * PI / 2, 0, 0))
		k.add(_cyl(1.0, 1.0, 20), "hull", Vector3(s * 2.0, AXIS, 0), _HX)
		k.add(_torus(1.03, 0.1), "steel", Vector3(s * 2.5, AXIS, 0), Vector3(0, 0, PI / 2))
		# Kenetlenme agzi: kisa boyun, celik halka, koyu kenetlenme yuzu.
		k.add(_cyl(0.95, 0.9, 20), "hull", Vector3(0, AXIS + s * 1.8, 0))
		k.add(_torus(1.0, 0.14), "steel", Vector3(0, AXIS + s * 1.45, 0))
		k.add(_torus(0.82, 0.09), "dark", Vector3(0, AXIS + s * DOCK_FACE, 0))
		# Yanasma isiklari: agzin iki yaninda, gelen gemiye hizayi gosterir.
		k.add(_sphere(0.09, 8), "red", Vector3(-1.15, AXIS + s * 1.9, 0))
		k.add(_sphere(0.09, 8), "green", Vector3(1.15, AXIS + s * 1.9, 0))


## Burnun gemi merkezine uzakligi (m). Gemi agi merkezde durur, burun -Z'dedir.
const SHIP_NOSE := 3.7
## Ana motor canının arka ucu (gemi yerel +Z).
const SHIP_TAIL := 4.4


## Siparis getiren gemi (Cygnus/Dragon benzeri). kind: "cargo" (kuru yuk,
## turuncu basincli kargo bolumu) ya da "tanker" (su / yakit: gumus tank).
## Yerel eksen: burun -Z'de (Godot'nun ileri yonu), orijin govdenin ortasinda.
static func ship_mesh(kind: String) -> ArrayMesh:
	var key := "ship:" + kind
	if not _meshes.has(key):
		var k := Kit.new(key)
		# Kenetlenme adaptoru ve konik on govde
		k.add(_cyl(0.75, 0.5, 20), "steel", Vector3(0, 0, -3.45), _HZ)
		k.add(_torus(0.78, 0.08), "dark", Vector3(0, 0, -3.68), Vector3(PI / 2, 0, 0))
		k.add(_cyl(1.35, 1.0, 24, 0.8), "hull", Vector3(0, 0, -2.7), Vector3(-PI / 2, 0, 0))
		# Servis govdesi
		k.add(_cyl(1.35, 2.6, 24), "hull", Vector3(0, 0, -0.9), _HZ)
		k.add(_torus(1.37, 0.07), "steel", Vector3(0, 0, 0.4), Vector3(PI / 2, 0, 0))
		if kind == "tanker":
			k.add(_capsule(1.2, 2.8, 20), "silver", Vector3(0, 0, 1.6), _HZ)
			for z in [1.0, 2.2]:
				k.add(_torus(1.22, 0.1), "blue", Vector3(0, 0, z), Vector3(PI / 2, 0, 0))
		else:
			k.add(_cyl(1.3, 2.4, 24), "orange", Vector3(0, 0, 1.6), _HZ)
			k.add(_torus(1.32, 0.07), "steel", Vector3(0, 0, 2.8), Vector3(PI / 2, 0, 0))
		# Kic ve ana motor
		k.add(_cyl(1.0, 0.6, 20, 1.3), "dark", Vector3(0, 0, 3.1), _HZ)
		k.add(_cyl(0.3, 1.0, 16, 0.75), "bell", Vector3(0, 0, 3.9), _HZ)
		# Gunes kanatlari
		for s in [-1.0, 1.0]:
			k.add(_box(Vector3(3.0, 0.05, 1.4)), "solar", Vector3(s * 2.95, 0, -0.9))
			k.beam(Vector3(s * 1.35, 0, -0.9), Vector3(s * 1.5, 0, -0.9), 0.1, "steel")
		# Yon kontrol iticileri (RCS) bloklari
		for c in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			k.add(_box(Vector3(0.3, 0.3, 0.4)), "dark", Vector3(c.x * 1.42, c.y * 1.42, -1.9))
		k.add(_cyl(0.45, 0.08, 16, 0.15), "dish", Vector3(0.6, 1.45, 0.0))
		k.add(_sphere(0.07, 8), "red", Vector3(-1.4, 0.5, -1.6))
		k.add(_sphere(0.07, 8), "green", Vector3(1.4, 0.5, -1.6))
		_meshes[key] = k.commit()
	return _meshes[key]


## Gemi hucresi (m): istasyon hucresinin yarisi (docs/11 G1).
const SHIP_CELL := CELL * 0.5
const ENGINE_BELL := 2.6              ## motor caninin boyu (m); agiz 0.4 + bu kadar geride

## Govdenin kapladigi parcalar (docs/11 §2.4): kargo, tanklar, yakit, batarya,
## omurga. Kokpit, kabin, halka, motor, panel, radyator ve aletler disarida.
## Kaportanin icindekiler. Disarida kalanlar: gunes paneli ve radyator (hep
## acik calisir), motor (kapaklar kapaliyken yanar), kokpit (kendi burnu) ve
## kenetlenme halkasi (yanasma yuzu).
const SHIP_COVERED := ["spine", "fuel_tank", "battery", "hold", "hold_solid",
	"tank_liquid", "tank_gas", "tank_cryo", "cabin", "science_deck", "lander", "robotic_arm"]
const HULL_HALF := 2.1                ## omurganin oturdugu yukseklik: eksenden bu kadar asagisi
const HULL_PLATE := 0.12              ## sac kalinligi
const HULL_MARGIN := 0.2              ## silindirin blok kenarindan iceride kaldigi pay

## Sinif seridi renkleri (gemi basina tek serit; BaseView.ship_accent secer).
const SHIP_ACCENTS := {
	"acc_orange": Color(0.9, 0.48, 0.16),
	"acc_blue": Color(0.2, 0.47, 0.86),
	"acc_gold": Color(0.86, 0.68, 0.24),
	"acc_green": Color(0.25, 0.68, 0.4),
	"acc_red": Color(0.78, 0.2, 0.18),
}


## Kaplanan hucrelerin silindir bloklari (2026-12-13): her satirda bitisik
## kaplanan hucreler bir x araligi; ardisik satirlarda ayni aralik tek blok.
## Doner [{ x0, x1, y0, y1 }] (hucre; x1, y1 haric).
static func hull_blocks(design: Array) -> Array:
	var cover := {}
	var y_lo := 1 << 30
	var y_hi := -(1 << 30)
	var x_lo := 1 << 30
	var x_hi := -(1 << 30)
	for e in design:
		if not SHIP_COVERED.has(String(e["p"])):
			continue
		for dx in int(e["w"]):
			for dy in int(e["h"]):
				var c := Vector2i(int(e["x"]) + dx, int(e["y"]) + dy)
				cover[c] = true
				y_lo = mini(y_lo, c.y)
				y_hi = maxi(y_hi, c.y)
				x_lo = mini(x_lo, c.x)
				x_hi = maxi(x_hi, c.x)
	var blocks: Array = []
	var open := {}    ## "x0:x1" -> blok (son satiri y1 - 1)
	for y in range(y_lo, y_hi + 1):
		var x := x_lo
		var row := {}
		while x <= x_hi:
			if not cover.has(Vector2i(x, y)):
				x += 1
				continue
			var x0 := x
			while cover.has(Vector2i(x, y)):
				x += 1
			var k := "%d:%d" % [x0, x]
			var b: Dictionary = open.get(k, {})
			if not b.is_empty() and int(b["y1"]) == y:
				b["y1"] = y + 1
			else:
				b = { "x0": x0, "x1": x, "y0": y, "y1": y + 1 }
				blocks.append(b)
			row[k] = b
		open = row
	return blocks


## Blogun silindiri: eksen gidis yonunde (Z), merkez x ve yaricap (m).
static func hull_cylinder(b: Dictionary) -> Dictionary:
	var w := (int(b["x1"]) - int(b["x0"])) * SHIP_CELL
	return {
		"cx": (int(b["x0"]) + int(b["x1"])) * 0.5 * SHIP_CELL,
		"r": maxf(w * 0.5 - HULL_MARGIN, 2.2),
		"z0": int(b["y0"]) * SHIP_CELL,
		"z1": int(b["y1"]) * SHIP_CELL,
	}


## Tasarimin govde kaplamasi (docs/11 §2.4, 2026-12-13): yan yana kaplanan
## parcalar gidis yonunde yatan tek bir silindirin icindedir; onu ve arkasi
## kapali. Disaridaki parcalar (motor, panel, kokpit, aletler...) kaplanmaz.
## Silindirin alt yarisi sabittir (bu ag); ust yarisi tepeden ortadan bolunen iki
## ceyrek kapaktir, yanlardaki menteselerinden iki yana acilir: kapaklar burada
## cizilmez, yalniz yerleri doner (ship_shell_leaf_mesh).
## Omurga: kokpitin sutununda, dolu hucreler boyunca kalin kiris.
## design: [{p,x,y,w,h}] (BaseView bicimi). Doner { mesh, hatches: [{cx, r, z0, z1}],
## lift } (x/z metre, tasarimin (0,0) hucresinin kuzeybati kosesine gore; lift:
## kizakta silindir zemine degmesin diye geminin kaldirilacagi yukseklik).
static func ship_hull(design: Array, accent: String) -> Dictionary:
	var occupied := {}
	var keel_x := -1
	var nose_y := 0
	for e in design:
		if String(e["p"]) == "cockpit":
			keel_x = int(e["x"])
			nose_y = int(e["y"])
		for dx in int(e["w"]):
			for dy in int(e["h"]):
				occupied[Vector2i(int(e["x"]) + dx, int(e["y"]) + dy)] = true
	var cyls: Array = []
	var lift := 0.0
	for b in hull_blocks(design):
		var c := hull_cylinder(b)
		cyls.append(c)
		lift = maxf(lift, float(c["r"]) - AXIS + 0.5)
	var key := "hull:%s:%d:%d:%s" % [accent, keel_x, nose_y, str(cyls)]
	if _meshes.has(key):
		return { "mesh": _meshes[key], "hatches": cyls, "lift": lift }
	var k := Kit.new("hull:" + accent)
	var t := HULL_PLATE
	for c in cyls:
		var cx: float = c["cx"]
		var r: float = c["r"]
		var z0: float = c["z0"]
		var z1: float = c["z1"]
		var o := Vector3(cx, AXIS, (z0 + z1) * 0.5)
		var length := z1 - z0
		var seg := _hull_segments(r)
		k.add(_shell(r, PI, TAU, length, seg, true), "hull", o)
		k.add(_shell(r - t, PI, TAU, length, seg, false), "inner", o)
		for end in [-1.0, 1.0]:
			k.add(_sector(r, PI, TAU, seg, end), "hull", o + Vector3(0, 0, end * length * 0.5))
			k.add(_sector(r - t, PI, TAU, seg, -end), "inner", o + Vector3(0, 0, end * (length * 0.5 - t)))
			# Ust yarinin sabit gobegi ve kenarinda koyu bir cember.
			var hub := r * HULL_HUB
			k.add(_sector(hub, 0.0, PI, seg, end), "hull", o + Vector3(0, 0, end * length * 0.5))
			k.add(_sector(hub, 0.0, PI, seg, -end), "inner", o + Vector3(0, 0, end * (length * 0.5 - t)))
			k.add(_ring_sector(hub - 0.12, hub, 0.0, PI, seg, end), "dark", o + Vector3(0, 0, end * (length * 0.5 + 0.01)))
			# Uc cemberi: koyu bir kusak.
			for i in seg:
				var a := PI + (i + 0.5) * PI / seg
				k.add(_box(Vector3(0.16, r * PI / seg + 0.02, 0.3)), "dark",
					o + Vector3(cos(a) * (r + 0.05), sin(a) * (r + 0.05), end * (length * 0.5 - 0.15)), Vector3(0, 0, a))
		# Menteseler ve sinif seridi (iki yanda, alt yarinin ustunde).
		for side in [-1.0, 1.0]:
			k.add(_cyl(0.16, length - 0.4, 10), "steel", o + Vector3(side * (r + 0.1), 0, 0), _HZ)
			var a := -0.3 if side > 0 else PI + 0.3
			k.add(_box(Vector3(0.05, 0.7, length - 0.8)), accent,
				o + Vector3(cos(a) * (r + 0.03), sin(a) * (r + 0.03), 0), Vector3(0, 0, a))
	# Omurga: kokpitin ortasindan geriye, kokpit sutunundaki dolu hucreler boyunca.
	if keel_x >= 0:
		var y := nose_y
		var bot := AXIS - HULL_HALF
		while occupied.has(Vector2i(keel_x, y)):
			var kz0 := (y + (0.5 if y == nose_y else 0.0)) * SHIP_CELL
			var kz1 := (y + 1) * SHIP_CELL
			k.add(_box(Vector3(1.0, 0.7, kz1 - kz0)), "dark", Vector3((keel_x + 0.5) * SHIP_CELL, bot + 0.6, (kz0 + kz1) * 0.5))
			y += 1
	_meshes[key] = k.commit()
	return { "mesh": _meshes[key], "hatches": cyls, "lift": lift }


## Silindir uclarinin ortasindaki sabit gobek (yaricap orani): kapaklar
## acilinca uc yuzunun yalniz dis halkasi kanatla doner, gobek yerinde kalir.
const HULL_HUB := 0.45


## Halka dilimi (z=0 duzleminde): r0..r1 arasi, a0..a1; normal Z yonunde nz.
static func _ring_sector(r0: float, r1: float, a0: float, a1: float, seg: int, nz: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := Vector3(0, 0, nz)
	for i in seg:
		var b0 := a0 + (a1 - a0) * i / seg
		var b1 := a0 + (a1 - a0) * (i + 1) / seg
		var c0 := Vector3(cos(b0), sin(b0), 0)
		var c1 := Vector3(cos(b1), sin(b1), 0)
		_quad(st, [c0 * r0, c1 * r0, c1 * r1, c0 * r1], [n, n, n, n], n)
	st.generate_tangents()
	return _piece(st)


static func _hull_segments(r: float) -> int:
	return clampi(int(r * 2.4), 12, 36)


## Silindir kesiti (Z boyunca length, merkez orijin): r yaricapli, a0..a1
## acilik yuzey (aci +X'ten yukari dogru); outward: normal disa mi.
static func _shell(r: float, a0: float, a1: float, length: float, seg: int, outward: bool) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := length * 0.5
	for i in seg:
		var b0 := a0 + (a1 - a0) * i / seg
		var b1 := a0 + (a1 - a0) * (i + 1) / seg
		var p00 := Vector3(cos(b0) * r, sin(b0) * r, -h)
		var p10 := Vector3(cos(b1) * r, sin(b1) * r, -h)
		var p01 := Vector3(cos(b0) * r, sin(b0) * r, h)
		var p11 := Vector3(cos(b1) * r, sin(b1) * r, h)
		var s := 1.0 if outward else -1.0
		var n0 := Vector3(cos(b0), sin(b0), 0) * s
		var n1 := Vector3(cos(b1), sin(b1), 0) * s
		_quad(st, [p00, p10, p11, p01], [n0, n1, n1, n0], (n0 + n1).normalized())
	st.generate_tangents()
	return _piece(st)


## Duz daire dilimi (z=0 duzleminde): merkez orijin, r yaricap, a0..a1; normal
## Z yonunde nz (+1/-1).
static func _sector(r: float, a0: float, a1: float, seg: int, nz: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := Vector3(0, 0, nz)
	for i in seg:
		var b0 := a0 + (a1 - a0) * i / seg
		var b1 := a0 + (a1 - a0) * (i + 1) / seg
		_tri(st, Vector3.ZERO, Vector3(cos(b0) * r, sin(b0) * r, 0), Vector3(cos(b1) * r, sin(b1) * r, 0), [n, n, n], n)
	st.generate_tangents()
	return _piece(st)


## Ucgen: on yuzu (Godot: saat yonu) face yonune bakacak sirayla eklenir.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ns: Array, face: Vector3) -> void:
	var pts := [a, b, c]
	var nn := ns.duplicate()
	if (b - a).cross(c - a).dot(face) > 0.0:
		pts = [a, c, b]
		nn = [ns[0], ns[2], ns[1]]
	for i in 3:
		var p: Vector3 = pts[i]
		st.set_normal(nn[i])
		st.set_uv(Vector2(p.x * 0.1, p.z * 0.1 + p.y * 0.1))
		st.add_vertex(p)


static func _quad(st: SurfaceTool, p: Array, n: Array, face: Vector3) -> void:
	_tri(st, p[0], p[1], p[2], [n[0], n[1], n[2]], face)
	_tri(st, p[0], p[2], p[3], [n[0], n[2], n[3]], face)


## Govde kapagi: silindirin ust yarisinin sol ceyregi (uclari dahil). Orijin
## mentese (silindirin sol kenari, eksen yuksekliginde, boyun ortasi); kapak +X
## yonunde tepeye uzanir. Sag kapak bunun X'te aynasidir.
static func ship_shell_leaf_mesh(r: float, length: float) -> ArrayMesh:
	var key := "leaf:%.2f:%.2f" % [r, length]
	if _meshes.has(key):
		return _meshes[key]
	var k := Kit.new(key)
	var t := HULL_PLATE
	var seg := maxi(_hull_segments(r) / 2, 6)
	var o := Vector3(r, 0, 0)
	k.add(_shell(r, PI * 0.5, PI, length, seg, true), "hull", o)
	k.add(_shell(r - t, PI * 0.5, PI, length, seg, false), "inner", o)
	for end in [-1.0, 1.0]:
		k.add(_ring_sector(r * HULL_HUB, r, PI * 0.5, PI, seg, end), "hull", o + Vector3(0, 0, end * length * 0.5))
		k.add(_ring_sector(r * HULL_HUB, r - t, PI * 0.5, PI, seg, -end), "inner", o + Vector3(0, 0, end * (length * 0.5 - t)))
		for i in seg:
			var a := PI * 0.5 + (i + 0.5) * PI * 0.5 / seg
			k.add(_box(Vector3(0.16, r * PI * 0.5 / seg + 0.02, 0.3)), "dark",
				o + Vector3(cos(a) * (r + 0.05), sin(a) * (r + 0.05), end * (length * 0.5 - 0.15)), Vector3(0, 0, a))
	# Tepedeki ek yeri: kapagin ic kenarinda ince koyu dudak.
	k.add(_box(Vector3(0.1, 0.2, length - 0.1)), "dark", o + Vector3(-0.05, r - 0.1, 0))
	_meshes[key] = k.commit()
	return _meshes[key]


## Alet ve kol tasiyan parcalarin cevre kafesi: kenarlarda dort kafes kiris.
static func _ship_frame(k: Kit, sx: float, sz: float, y: float) -> void:
	var hx := sx * 0.5 - 0.6
	var hz := sz * 0.5 - 0.6
	k.truss(Vector3(-hx, y, -hz), Vector3(hx, y, -hz), 0.6, 0.05)
	k.truss(Vector3(-hx, y, hz), Vector3(hx, y, hz), 0.6, 0.05)
	k.truss(Vector3(-hx, y, -hz), Vector3(-hx, y, hz), 0.6, 0.05)
	k.truss(Vector3(hx, y, -hz), Vector3(hx, y, hz), 0.6, 0.05)


## Kizak besigi: silindirli gemi kizakta lift kadar yukarida durur; her blogun
## iki ucunda zeminden silindirin altina V ayakli bir besik.
static func ship_cradle_mesh(cyls: Array, lift: float) -> ArrayMesh:
	var key := "cradle:%.2f:%s" % [lift, str(cyls)]
	if _meshes.has(key):
		return _meshes[key]
	var k := Kit.new("cradle")
	for c in cyls:
		var cx: float = c["cx"]
		var r: float = c["r"]
		var z0: float = c["z0"]
		var z1: float = c["z1"]
		var bottom := AXIS - r
		for z in [z0 + 1.2, z1 - 1.2]:
			var top := Vector3(cx, bottom - 0.1, z)
			for side in [-1.0, 1.0]:
				var arm := Vector3(cx + side * r * 0.55, AXIS - r * 0.84, z)
				var foot := Vector3(cx + side * (r * 0.7 + 1.0), -lift, z)
				k.beam(foot, arm, 0.35, "steel")
				k.beam(arm, top, 0.3, "steel")
				k.add(_box(Vector3(1.4, 0.3, 1.4)), "dark", foot + Vector3(0, 0.15, 0))
			k.beam(Vector3(cx - r * 0.7 - 1.0, -lift + 0.4, z), Vector3(cx + r * 0.7 + 1.0, -lift + 0.4, z), 0.3, "steel")
	_meshes[key] = k.commit()
	return _meshes[key]


## Gemi parcasinin agi (docs/11 §2.2). Orijin parcanin kapladigi alanin
## ortasi, eksen AXIS yuksekliginde; burun -Z (kuzey), motor agzi +Z (guney).
static func ship_part_mesh(pid: String, w: int, h: int) -> ArrayMesh:
	var key := "part:%s:%d:%d" % [pid, w, h]
	if _meshes.has(key):
		return _meshes[key]
	var k := Kit.new(key)
	var sx := SHIP_CELL * w
	var sz := SHIP_CELL * h
	match pid:
		"cockpit":
			k.add(_cyl(1.85, 2.4, 28), "hull", Vector3(0, AXIS, 0.95), _HZ)
			k.add(_cyl(1.85, 1.6, 28, 0.6), "hull", Vector3(0, AXIS, -1.05), Vector3(-PI / 2, 0, 0))
			k.add(_sphere(0.6, 16), "hull", Vector3(0, AXIS, -1.85))
			for x in [-0.7, 0.0, 0.7]:
				k.add(_box(Vector3(0.5, 0.34, 0.12)), "win", Vector3(x, AXIS + 1.05, -1.15), Vector3(-0.75, 0, 0))
			k.add(_torus(1.86, 0.08, 28), "dark", Vector3(0, AXIS, 2.1), Vector3(PI / 2, 0, 0))
			k.add(_sphere(0.09, 8), "red", Vector3(-1.85, AXIS, 0.8))
			k.add(_sphere(0.09, 8), "green", Vector3(1.85, AXIS, 0.8))
		"spine":
			k.truss(Vector3(0, AXIS, -sz * 0.5), Vector3(0, AXIS, sz * 0.5), 1.1, 0.07)
			k.truss(Vector3(-sx * 0.5, AXIS, 0), Vector3(sx * 0.5, AXIS, 0), 1.1, 0.07)
		"engine":
			# Itme cercevesi (kutu ve govdeye dayanan kirisler), bogaz ve iri can.
			k.add(_box(Vector3(3.2, 2.8, 1.2)), "dark", Vector3(0, AXIS, -1.8))
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				k.beam(Vector3(c.x * 1.4, AXIS + c.y * 1.2, -1.2), Vector3(c.x * 0.45, AXIS + c.y * 0.45, 0.1), 0.16, "steel")
			k.add(_cyl(0.6, 0.7, 18), "steel", Vector3(0, AXIS, 0.05), _HZ)
			k.add(_cyl(0.55, ENGINE_BELL, 28, 2.05), "bell", Vector3(0, AXIS, 0.4 + ENGINE_BELL * 0.5), _HZ)
			k.add(_torus(2.05, 0.07, 28), "steel", Vector3(0, AXIS, 0.4 + ENGINE_BELL), Vector3(PI / 2, 0, 0))
		"fuel_tank":
			# Eksen boyunca yatik silindir tank.
			k.add(_capsule(1.6, sz - 0.4, 24), "silver", Vector3(0, AXIS, 0), _HZ)
			for z in [-sz * 0.22, sz * 0.22]:
				k.add(_torus(1.62, 0.07, 24), "steel", Vector3(0, AXIS, z), Vector3(PI / 2, 0, 0))
			for z in [-sz * 0.3, sz * 0.3]:
				k.beam(Vector3(-1.4, AXIS - 1.6, z), Vector3(1.4, AXIS - 1.6, z), 0.18, "steel")
		"hold":
			# Kargo konteyneri ve onu tutan kizaklar.
			k.add(_box(Vector3(sx - 1.4, 2.4, sz - 1.2)), "orange", Vector3(0, AXIS, 0))
			for x in [-(sx - 1.4) * 0.5, (sx - 1.4) * 0.5]:
				k.add(_box(Vector3(0.12, 2.5, sz - 1.0)), "steel", Vector3(x, AXIS, 0))
			k.add(_box(Vector3(sx - 1.0, 0.2, sz - 0.8)), "steel", Vector3(0, AXIS - 1.3, 0))
		"tank_liquid", "tank_gas", "tank_cryo":
			# Eksen boyunca iki yatik silindir: govdenin icine sigar.
			var m := { "tank_liquid": "silver", "tank_gas": "silver", "tank_cryo": "hull" }[pid] as String
			var band := { "tank_liquid": "blue", "tank_gas": "steel", "tank_cryo": "dish" }[pid] as String
			var tr := minf(1.75, sx * 0.25 - 0.15)
			for x in [-sx * 0.25, sx * 0.25]:
				k.add(_capsule(tr, sz - 0.8, 24), m, Vector3(x, AXIS, 0), _HZ)
				for z in [-sz * 0.3, 0.0, sz * 0.3]:
					k.add(_torus(tr + 0.02, 0.1, 24), band, Vector3(x, AXIS, z), Vector3(PI / 2, 0, 0))
			for z in [-sz * 0.35, -sz * 0.12, sz * 0.12, sz * 0.35]:
				k.beam(Vector3(-sx * 0.5 + 0.5, AXIS - tr, z), Vector3(sx * 0.5 - 0.5, AXIS - tr, z), 0.2, "steel")
		"hold_solid":
			k.add(_box(Vector3(sx - 1.2, 3.2, sz - 1.2)), "orange", Vector3(0, AXIS, 0))
			for x in [-sx * 0.25, sx * 0.25]:
				k.add(_box(Vector3(0.18, 3.3, sz - 1.0)), "steel", Vector3(x, AXIS, 0))
			for z in [-sz * 0.25, sz * 0.25]:
				k.add(_box(Vector3(sx - 1.0, 3.3, 0.18)), "steel", Vector3(0, AXIS, z))
		"radiator":
			# Gemi radyatoru: govdeden yana uzanan isi kanadi, dipte toplayici boru.
			k.truss(Vector3(-sx * 0.5, AXIS, 0), Vector3(sx * 0.5, AXIS, 0), 0.5, 0.05)
			k.add(_box(Vector3(sx - 0.6, 0.06, sz - 1.4)), "rad", Vector3(0, AXIS + 0.35, 0))
			k.add(_cyl(0.18, sx - 0.6, 12), "steel", Vector3(0, AXIS + 0.35, -(sz - 1.4) * 0.5), _HX)
			k.add(_cyl(0.18, sx - 0.6, 12), "steel", Vector3(0, AXIS + 0.35, (sz - 1.4) * 0.5), _HX)
		"cabin":
			k.add(_cyl(1.7, sz - 1.0, 24), "hull", Vector3(0, AXIS, 0), _HZ)
			for z in [-0.9, 0.0, 0.9]:
				k.add(_cyl(0.22, 0.1, 12), "win", Vector3(1.66, AXIS + 0.4, z), Vector3(0, 0, PI / 2))
				k.add(_cyl(0.22, 0.1, 12), "win", Vector3(-1.66, AXIS + 0.4, z), Vector3(0, 0, PI / 2))
			k.add(_sphere(0.07, 8), "lamp", Vector3(0, AXIS + 1.72, 0))
		"science_deck":
			# Bilim Guvertesi (docs/11 G14): kafes guverte, ortada basincli
			# laboratuvar; arkada radar canagi, onde spektrometre teleskobu,
			# yanda dozimetre kutusu.
			_ship_frame(k, sx, sz, AXIS - 1.2)
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				k.beam(Vector3(c.x * (sx * 0.5 - 0.7), AXIS - 1.2, c.y * (sz * 0.5 - 0.7)),
					Vector3(c.x * 1.6, AXIS + 0.2, c.y * 1.6), 0.14, "steel")
			k.add(_cyl(1.9, 2.6, 24), "hull", Vector3(0, AXIS, 0.4))
			k.add(_cyl(1.6, 0.6, 24, 1.1), "hull", Vector3(0, AXIS + 1.6, 0.4))
			k.add(_torus(1.92, 0.08, 24), "dark", Vector3(0, AXIS + 0.6, 0.4))
			for a in [0.0, 2.1, 4.2]:
				k.add(_box(Vector3(0.5, 0.36, 0.1)), "win", Vector3(sin(a) * 1.9, AXIS + 0.4, 0.4 + cos(a) * 1.9),
					Vector3(0, a, 0))
			# Radar canagi ayri dugumdur (science_dish_mesh): arastirirken doner.
			k.beam(Vector3(0, AXIS + 1.8, 0.4), Vector3(0, AXIS + 3.4, -2.6), 0.16, "steel")
			k.add(_cyl(0.75, 3.4, 18), "dark", Vector3(-sx * 0.5 + 1.6, AXIS + 0.6, sz * 0.5 - 2.2), Vector3(-0.45, 0, 0))
			k.add(_cyl(0.6, 0.1, 18), "win", Vector3(-sx * 0.5 + 1.6, AXIS + 1.35, sz * 0.5 - 3.7), Vector3(-0.45, 0, 0))
			k.add(_box(Vector3(1.3, 1.1, 1.3)), "hull", Vector3(sx * 0.5 - 1.6, AXIS - 0.4, sz * 0.5 - 1.8))
			k.add(_box(Vector3(1.32, 0.12, 1.32)), "gold", Vector3(sx * 0.5 - 1.6, AXIS + 0.1, sz * 0.5 - 1.8))
			k.add(_sphere(0.1, 8), "green", Vector3(sx * 0.5 - 1.6, AXIS + 0.25, sz * 0.5 - 1.8))
			k.beam(Vector3(sx * 0.5 - 1.6, AXIS + 0.2, sz * 0.5 - 1.8), Vector3(sx * 0.5 - 1.6, AXIS + 2.2, sz * 0.5 - 1.8), 0.05, "steel")
		"lander":
			# Kenetlenme besigi; inis aracinin kendisi ayri dugum (lander_mesh):
			# arastirirken kopup yuzeye iner.
			_ship_frame(k, sx, sz, AXIS - 1.4)
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				k.add(_cyl(0.6, 0.2, 12), "dark", Vector3(c.x * (sx * 0.5 - 1.0), AXIS - 1.35, c.y * (sz * 0.5 - 1.0)))
		"robotic_arm":
			# Katlanmis robotik kol: doner taban, iki kol parcasi, uc tutucu.
			_ship_frame(k, sx, sz, AXIS - 1.4)
			var j0 := Vector3(0, AXIS - 0.4, 2.4)
			var j1 := Vector3(-1.8, AXIS + 2.6, -1.0)
			var j2 := Vector3(1.6, AXIS + 3.6, -3.4)
			k.add(_cyl(1.8, 1.2, 24), "steel", Vector3(0, AXIS - 0.8, 2.4))
			k.add(_sphere(0.8, 14), "orange", j0)
			k.beam(j0, j1, 0.8, "hull")
			k.add(_sphere(0.68, 14), "orange", j1)
			k.beam(j1, j2, 0.62, "hull")
			k.add(_sphere(0.5, 12), "orange", j2)
			for f in [-0.5, 0.5]:
				k.beam(j2, j2 + Vector3(f, 1.0, -0.9), 0.2, "steel")
			k.add(_box(Vector3(2.0, 1.4, 2.0)), "dark", Vector3(-sx * 0.5 + 1.8, AXIS - 0.6, sz * 0.5 - 1.8))
		"dock_ring":
			k.add(_cyl(1.1, 2.6, 20), "hull", Vector3(0, AXIS, 0), _HZ)
			k.add(_cyl(0.9, 1.4, 20), "hull", Vector3(0, AXIS + 1.1, 0))
			k.add(_torus(0.95, 0.15), "steel", Vector3(0, AXIS + 1.8, 0))
			k.add(_torus(0.75, 0.08), "dark", Vector3(0, AXIS + 1.85, 0))
			k.add(_sphere(0.08, 8), "green", Vector3(1.05, AXIS + 1.5, 0))
		"solar":
			# Gunes paneli kanadi: X boyunca uzanan kafes kol, ustte hucreler.
			k.truss(Vector3(-sx * 0.5, AXIS, 0), Vector3(sx * 0.5, AXIS, 0), 0.6, 0.05)
			k.add(_box(Vector3(sx - 0.8, 0.06, sz - 1.2)), "solar", Vector3(0, AXIS + 0.5, 0))
			k.add(_box(Vector3(sx - 0.8, 0.03, sz - 1.2)), "back", Vector3(0, AXIS + 0.45, 0))
			for z in [-(sz - 1.2) * 0.5, (sz - 1.2) * 0.5]:
				k.beam(Vector3(-sx * 0.5 + 0.4, AXIS + 0.44, z), Vector3(sx * 0.5 - 0.4, AXIS + 0.44, z), 0.07)
			for x in [-sx * 0.25, sx * 0.25]:
				k.beam(Vector3(x, AXIS + 0.44, -(sz - 1.2) * 0.5), Vector3(x, AXIS + 0.44, (sz - 1.2) * 0.5), 0.06)
		"battery":
			k.add(_box(Vector3(3.4, 0.2, 3.4)), "truss", Vector3(0, AXIS - 1.0, 0))
			for i in 2:
				for j in 2:
					var bp := Vector3(-0.8 + i * 1.6, AXIS - 0.3, -0.8 + j * 1.6)
					k.add(_box(Vector3(1.35, 1.2, 1.35)), "fabric" if (i + j) % 2 == 0 else "hull", bp)
					k.add(_box(Vector3(0.5, 0.12, 0.5)), "dark", bp + Vector3(0, 0.66, 0))
			k.add(_sphere(0.07, 8), "green", Vector3(1.6, AXIS + 0.4, 0))
		_:
			k.add(_box(Vector3(sx - 1.0, 2.0, sz - 1.0)), "hull", Vector3(0, AXIS, 0))
	_meshes[key] = k.commit()
	return _meshes[key]


## Bilim Guvertesinin radar canagi: kok kirisin ucunda (0, AXIS+3.4, -2.6).
static func science_dish_mesh() -> ArrayMesh:
	if _meshes.has("sci_dish"):
		return _meshes["sci_dish"]
	var k := Kit.new("sci_dish")
	k.add(_sphere(0.3, 10), "steel", Vector3.ZERO)
	k.add(_cyl(2.6, 0.18, 32, 0.5), "dish", Vector3(0, 0.2, -0.3), Vector3(0.6, 0, 0))
	k.add(_sphere(0.22, 10), "dark", Vector3(0, 1.0, 0.4))
	for a in [0.0, 2.1, 4.2]:
		k.beam(Vector3(sin(a) * 2.0, 0.3, -0.3 + cos(a) * 1.2), Vector3(0, 1.0, 0.4), 0.05, "steel")
	_meshes["sci_dish"] = k.commit()
	return _meshes["sci_dish"]


## Inis araci: altin govde, dort ayak, ust canak; orijin govde ekseninde
## (parca icinde (0, AXIS, 0)). sx/sz: parcanin boyu (ayaklar kenara uzanir).
static func lander_mesh(sx: float, sz: float) -> ArrayMesh:
	var key := "lander:%d:%d" % [roundi(sx), roundi(sz)]
	if _meshes.has(key):
		return _meshes[key]
	var k := Kit.new(key)
	k.add(_cyl(2.0, 2.0, 8), "gold", Vector3(0, -0.1, 0))
	k.add(_cyl(1.4, 0.8, 8, 0.9), "gold", Vector3(0, 1.3, 0))
	k.add(_cyl(0.5, 0.9, 16, 1.0), "bell", Vector3(0, -1.4, 0))
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var hip := Vector3(c.x * 1.4, -0.2, c.y * 1.4)
		var foot := Vector3(c.x * (sx * 0.5 - 1.0), -1.2, c.y * (sz * 0.5 - 1.0))
		k.beam(hip, foot, 0.12, "steel")
		k.add(_cyl(0.45, 0.12, 12), "steel", foot)
	k.add(_cyl(0.9, 0.12, 20, 0.25), "dish", Vector3(0.8, 2.0, 0), Vector3(0, 0, -0.5))
	_meshes[key] = k.commit()
	return _meshes[key]


## Gemi Limani (docs/11 G9): kafes kutu, ustte ve altta kenetlenme adaptoru.
## Koridor (3 hucre) ve yanasan gemi BaseView'da cizilir.
static func _ship_port(k: Kit) -> void:
	var a := 1.5
	var cs := [Vector3(-a, 0, -a), Vector3(a, 0, -a), Vector3(a, 0, a), Vector3(-a, 0, a)]
	for i in 4:
		var c0: Vector3 = cs[i]
		var c1: Vector3 = cs[(i + 1) % 4]
		for y in [AXIS - 1.2, AXIS + 1.2]:
			k.beam(c0 + Vector3(0, y, 0), c1 + Vector3(0, y, 0), 0.14)
		k.beam(c0 + Vector3(0, AXIS - 1.2, 0), c0 + Vector3(0, AXIS + 1.2, 0), 0.14)
		k.beam(c0 + Vector3(0, AXIS - 1.2, 0), c1 + Vector3(0, AXIS + 1.2, 0), 0.07)
	k.add(_box(Vector3(1.6, 1.6, 1.6)), "dark", Vector3(0, AXIS, 0))
	for s in [-1.0, 1.0]:
		k.add(_cyl(1.0, 0.5, 20), "steel", Vector3(0, AXIS + s * 1.45, 0))
		k.add(_torus(0.95, 0.12), "orange", Vector3(0, AXIS + s * 1.75, 0))
	k.add(_sphere(0.09, 8), "green", Vector3(1.6, AXIS + 1.3, 1.6))
	k.add(_sphere(0.09, 8), "red", Vector3(-1.6, AXIS + 1.3, -1.6))


## Liman koridoru: limandan dikey (asagi ya da yukari) uzanan kafes, ucunda
## kenetlenme adaptoru. length metre; orijin limanin ekseni, +Y ya da -Y.
static func port_corridor_mesh(length: float, up: bool) -> ArrayMesh:
	var key := "corridor:%.1f:%s" % [length, up]
	if _meshes.has(key):
		return _meshes[key]
	var k := Kit.new(key)
	var s := 1.0 if up else -1.0
	var a := Vector3(0, AXIS + s * 1.9, 0)
	var b := Vector3(0, AXIS + s * length, 0)
	k.truss(a, b, 1.4, 0.09)
	k.add(_cyl(0.6, length - 2.6, 14), "hull", (a + b) * 0.5 + Vector3(0, 0, 0))
	k.add(_cyl(1.0, 0.4, 20), "steel", b - Vector3(0, s * 0.2, 0))
	k.add(_torus(0.95, 0.1), "orange", b)
	_meshes[key] = k.commit()
	return _meshes[key]


## Basincli gemi parcalari: aralarinda basincli tunel, digerlerinde kafes.
const SHIP_PRESSURIZED := ["cockpit", "cabin", "dock_ring"]


## Iki gemi hucresinin merkezini baglayan parca: along_x ise X ekseninde,
## degilse Z ekseninde, uzunluk SHIP_CELL, orijin ortada.
static func ship_link_mesh(pressurized: bool, along_x: bool) -> ArrayMesh:
	var key := "slink:%s:%s" % [pressurized, along_x]
	if _meshes.has(key):
		return _meshes[key]
	var k := Kit.new(key)
	var half := SHIP_CELL * 0.5
	var a := Vector3(-half, AXIS, 0) if along_x else Vector3(0, AXIS, -half)
	var b := -a + Vector3(0, AXIS * 2, 0)
	if pressurized:
		k.add(_cyl(0.75, SHIP_CELL, 18), "hull", Vector3(0, AXIS, 0), _HX if along_x else _HZ)
		var ring_rot := Vector3(0, 0, PI / 2) if along_x else Vector3(PI / 2, 0, 0)
		for f in [-0.25, 0.25]:
			k.add(_torus(0.78, 0.06, 18), "steel", Vector3(f * SHIP_CELL, AXIS, 0) if along_x
				else Vector3(0, AXIS, f * SHIP_CELL), ring_rot)
	else:
		k.truss(a, b, 0.9, 0.07)
	_meshes[key] = k.commit()
	return _meshes[key]


static func _truss_node(k: Kit) -> void:
	# Yapisal omurga dugumu: kutu kafes + dort yone cikan baglanti flanslari.
	var a := 1.6
	var y0 := AXIS - a
	var y1 := AXIS + a
	var cs := [Vector3(-a, 0, -a), Vector3(a, 0, -a), Vector3(a, 0, a), Vector3(-a, 0, a)]
	for i in 4:
		var c0: Vector3 = cs[i]
		var c1: Vector3 = cs[(i + 1) % 4]
		k.beam(c0 + Vector3(0, y0, 0), c1 + Vector3(0, y0, 0), 0.16)
		k.beam(c0 + Vector3(0, y1, 0), c1 + Vector3(0, y1, 0), 0.16)
		k.beam(c0 + Vector3(0, y0, 0), c0 + Vector3(0, y1, 0), 0.16)
		k.beam(c0 + Vector3(0, y0, 0), c1 + Vector3(0, y1, 0), 0.08)
	k.add(_box(Vector3(1.2, 1.0, 1.2)), "dark", Vector3(0, AXIS, 0))
	k.add(_cyl(0.18, 4.0, 10), "steel", Vector3(0, AXIS + a + 0.2, 0), _HX)
	k.add(_cyl(0.18, 4.0, 10), "steel", Vector3(0, AXIS + a + 0.2, 0), _HZ)


static func _corridor(k: Kit) -> void:
	# Basincli koridor: dort yone agzi olan kisa, bos gecit dugumu. Govdesi
	# yasam ve laboratuvar modullerinden belirgin bicimde incedir.
	k.add(_sphere(1.5, 20), "hull", Vector3(0, AXIS, 0))
	k.add(_cyl(1.05, 5.4, 20), "hull", Vector3(0, AXIS, 0), _HX)
	k.add(_cyl(1.05, 5.4, 20), "hull", Vector3(0, AXIS, 0), _HZ)
	for s in [-1.0, 1.0]:
		k.add(_torus(1.08, 0.11), "steel", Vector3(s * 2.7, AXIS, 0), Vector3(0, 0, PI / 2))
		k.add(_torus(1.08, 0.11), "steel", Vector3(0, AXIS, s * 2.7), Vector3(PI / 2, 0, 0))
		k.add(_torus(1.08, 0.06), "back", Vector3(s * 1.7, AXIS, 0), Vector3(0, 0, PI / 2))
		k.add(_torus(1.08, 0.06), "back", Vector3(0, AXIS, s * 1.7), Vector3(PI / 2, 0, 0))
	_porthole(k, 1.5, 0.0, 0.0, 0.26)


static func _anchor(k: Kit) -> void:
	# Capa (docs/11 G12): kafes dugumu, altinda kayaya cakili kazik, ustunde
	# genis gunes paneli ve radyator kanadi.
	_truss_node(k)
	k.add(_cyl(0.35, 3.0, 12), "dark", Vector3(0, AXIS - 3.0, 0))
	k.add(_cyl(0.6, 0.2, 6), "steel", Vector3(0, AXIS - 4.4, 0))
	k.add(_box(Vector3(5.0, 0.06, 1.8)), "solar", Vector3(0, AXIS + 2.4, 0))
	k.add(_box(Vector3(0.06, 1.6, 3.0)), "rad", Vector3(-1.9, AXIS, 0))
	k.add(_sphere(0.1, 8), "lamp", Vector3(1.3, AXIS + 1.7, 1.3))


## Kusak Cekirdegi: Capa'nin bos uzaydaki kardesi. Kafes dugumu, govde,
## ustunde panel, yaninda radyator, altinda Dunya'ya bakan kucuk anten.
static func _belt_core(k: Kit) -> void:
	_truss_node(k)
	k.add(_box(Vector3(2.2, 1.6, 2.2)), "hull", Vector3(0, AXIS + 0.2, 0))
	k.truss(Vector3(0, AXIS + 1.0, 0), Vector3(0, AXIS + 2.5, 0), 0.5, 0.06)
	k.add(_box(Vector3(6.4, 0.06, 2.2)), "solar", Vector3(0, AXIS + 2.6, 0))
	k.add(_box(Vector3(0.06, 1.8, 3.4)), "rad", Vector3(-2.2, AXIS + 0.2, 0))
	k.add(_cyl(0.12, 0.9, 8), "dark", Vector3(0, AXIS - 1.1, 0))
	k.add(_cyl(1.1, 0.12, 20), "steel", Vector3(0, AXIS - 1.6, 0))
	k.add(_sphere(0.1, 8), "lamp", Vector3(1.3, AXIS + 1.2, 1.3))


## Gunes Dizisi: kafes cerceveye gerili ince film; hucreyi dolduran duz panel.
static func _sps_array(k: Kit) -> void:
	var y := AXIS + 0.6
	k.add(_box(Vector3(9.2, 0.05, 9.2)), "solar", Vector3(0, y, 0))
	k.add(_box(Vector3(9.2, 0.02, 9.2)), "back", Vector3(0, y - 0.04, 0))
	for s in [-4.6, 0.0, 4.6]:
		k.beam(Vector3(s, y - 0.1, -4.6), Vector3(s, y - 0.1, 4.6), 0.09)
		k.beam(Vector3(-4.6, y - 0.1, s), Vector3(4.6, y - 0.1, s), 0.09)
	k.add(_box(Vector3(1.2, 1.0, 1.2)), "dark", Vector3(0, AXIS - 0.2, 0))


## Aktarim Modulu: faz dizili verici. Govde, direk ve Dunya'ya (asagi) bakan
## genis duz anten; ustunde atik isi icin radyator.
static func _sps_beam(k: Kit) -> void:
	k.add(_box(Vector3(2.4, 1.8, 2.4)), "hull", Vector3(0, AXIS, 0))
	k.truss(Vector3(0, AXIS - 0.9, 0), Vector3(0, AXIS - 2.4, 0), 0.7, 0.07)
	k.add(_cyl(4.3, 0.06, 32), "steel", Vector3(0, AXIS - 2.48, 0))
	k.add(_cyl(4.2, 0.18, 32), "gold", Vector3(0, AXIS - 2.6, 0))
	k.add(_box(Vector3(0.06, 1.6, 3.0)), "rad", Vector3(1.6, AXIS + 1.6, 0))
	k.add(_sphere(0.1, 8), "lamp", Vector3(-1.1, AXIS + 1.0, 1.1))


## Guc Alicisi: direk ucunda, isin demetini toplayan yassi anten agi.
static func _rectenna(k: Kit) -> void:
	k.add(_box(Vector3(1.4, 1.4, 1.4)), "dark", Vector3(0, AXIS, 0))
	k.truss(Vector3(0, AXIS + 0.7, 0), Vector3(0, AXIS + 2.5, 0), 0.7, 0.07)
	k.add(_cyl(3.1, 0.05, 24), "steel", Vector3(0, AXIS + 2.55, 0))
	k.add(_cyl(3.0, 0.1, 24), "gold", Vector3(0, AXIS + 2.64, 0))
	k.add(_sphere(0.1, 8), "lamp", Vector3(0.5, AXIS + 0.95, 0.5))


static func _warehouse(k: Kit) -> void:
	# Dis kargo tasiyicisi (ELC benzeri): duz palet uzerinde ORU kutulari.
	k.add(_box(Vector3(7.0, 0.3, 4.6)), "truss", Vector3(0, AXIS - 1.2, 0))
	var sizes := [Vector3(1.6, 1.2, 1.4), Vector3(1.2, 1.6, 1.2), Vector3(2.0, 1.0, 1.6),
		Vector3(1.4, 1.4, 1.4), Vector3(1.0, 0.8, 1.2)]
	var spots := [Vector3(-2.4, 0, -1.1), Vector3(-0.6, 0, -1.2), Vector3(1.6, 0, -1.0),
		Vector3(-1.8, 0, 1.2), Vector3(0.6, 0, 1.1)]
	for i in sizes.size():
		var s: Vector3 = sizes[i]
		var mat_name := "fabric" if i % 2 == 0 else "hull"
		k.add(_box(s), mat_name, spots[i] + Vector3(0, AXIS - 1.2 + s.y * 0.5, 0))
	k.add(_box(Vector3(1.6, 1.0, 1.4)), "gold", Vector3(2.4, AXIS - 0.55, 1.2))
	k.add(_box(Vector3(1.0, 1.0, 1.0)), "dark", Vector3(0, AXIS, 0))


static func _solar(k: Kit) -> void:
	k.add(_box(Vector3(1.4, 1.4, 1.4)), "dark", Vector3(0, AXIS, 0))
	k.truss(Vector3(0, AXIS + 0.7, 0), Vector3(0, AXIS + 3.8, 0), 0.7, 0.07)
	if _mast:
		return
	# Sabit kopya (taslak, insaat): kanatlar varsayilan gunese doner.
	_solar_wing(k, Transform3D(solar_wing_basis(SUN_DIR.normalized()), SOLAR_PIVOT))


## Kanatlarin gunese bakan duzeni (modul uzayinda): once direk ekseni (y)
## etrafinda, sonra kanat ekseni (x) etrafinda; panel normali gunese bakar.
static func solar_wing_basis(sun_local: Vector3) -> Basis:
	var s := sun_local.normalized()
	return Basis(Vector3.UP, atan2(s.x, s.z)) * Basis(Vector3.RIGHT, acos(clampf(s.y, -1.0, 1.0)))


## Kanatlar, gobek ve kirislar; mafsal (SOLAR_PIVOT) orijinde.
static func _solar_wing(k: Kit, piv: Transform3D) -> void:
	k.add_xf(_cyl(0.55, 0.7, 16), "steel", piv * Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0, -0.2, 0)))
	for s in [-1.0, 1.0]:
		k.add_xf(_box(Vector3(4.3, 0.05, 7.4)), "solar", piv * Transform3D(Basis(), Vector3(s * 2.65, 0, 0)))
		k.add_xf(_box(Vector3(4.3, 0.02, 7.4)), "back", piv * Transform3D(Basis(), Vector3(s * 2.65, -0.04, 0)))
		for z in [-3.75, 3.75]:
			_beam_xf(k, piv, Vector3(s * 0.5, -0.06, z), Vector3(s * 4.8, -0.06, z), 0.07)
		_beam_xf(k, piv, Vector3(s * 4.8, -0.06, -3.75), Vector3(s * 4.8, -0.06, 3.75), 0.07)
	_beam_xf(k, piv, Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), 0.2, "steel")


const SOLAR_PIVOT := Vector3(0, AXIS + 4.3, 0)


static func _beam_xf(k: Kit, xf: Transform3D, a: Vector3, b: Vector3, t: float, m := "truss") -> void:
	k.beam(xf * a, xf * b, t, m)


static func _battery(k: Kit) -> void:
	# Batarya ORU dizisi: kafes uzerinde iki sira kutu, ustte termal kaplama.
	k.add(_box(Vector3(6.0, 0.25, 3.2)), "truss", Vector3(0, AXIS - 1.0, 0))
	for i in 4:
		for j in 2:
			var p := Vector3(-2.2 + i * 1.47, AXIS - 0.3, -0.75 + j * 1.5)
			k.add(_box(Vector3(1.25, 1.2, 1.25)), "fabric" if (i + j) % 2 == 0 else "hull", p)
			k.add(_box(Vector3(0.5, 0.12, 0.5)), "dark", p + Vector3(0, 0.66, 0))
	k.add(_box(Vector3(1.0, 1.0, 1.0)), "dark", Vector3(0, AXIS, 0))
	k.add(_sphere(0.07, 8), "green", Vector3(2.9, AXIS + 0.5, 0))


static func _radiator(k: Kit) -> void:
	k.add(_box(Vector3(1.6, 1.2, 1.6)), "hull", Vector3(0, AXIS, 0))
	k.truss(Vector3(0, AXIS + 0.6, 0), Vector3(0, AXIS + 2.4, 0), 0.6, 0.06)
	# Radyator kanatlari gunese KENARINI doner: isinan yuzey uzaya bakar.
	var piv := Transform3D(Basis.from_euler(Vector3(0, atan2(SUN_DIR.x, SUN_DIR.z), 0)),
		Vector3(0, AXIS + 2.6, 0))
	_beam_xf(k, piv, Vector3(-3.4, 0, 0), Vector3(3.4, 0, 0), 0.18, "steel")
	for x in [-3.0, -1.0, 1.0, 3.0]:
		k.add_xf(_box(Vector3(0.06, 3.4, 6.6)), "rad", piv * Transform3D(Basis(), Vector3(x, 1.9, 0)))
		_beam_xf(k, piv, Vector3(x, 0, 0), Vector3(x, 0.2, 0), 0.12, "steel")


static func _water_tank(k: Kit) -> void:
	for x in [-2.2, 2.2]:
		k.add(_sphere(2.05, 24), "fabric", Vector3(x, AXIS + 0.2, 0))
		k.add(_torus(2.07, 0.08, 28), "steel", Vector3(x, AXIS + 0.2, 0))
	for z in [-2.3, 2.3]:
		k.beam(Vector3(-4.2, AXIS - 1.9, z), Vector3(4.2, AXIS - 1.9, z), 0.16)
		k.beam(Vector3(-4.2, AXIS - 1.9, z), Vector3(-4.2, AXIS + 2.2, z), 0.14)
		k.beam(Vector3(4.2, AXIS - 1.9, z), Vector3(4.2, AXIS + 2.2, z), 0.14)
	k.add(_cyl(0.14, 1.2, 10), "steel", Vector3(0, AXIS + 0.2, 0), _HX)
	k.add(_box(Vector3(0.9, 0.6, 0.9)), "dark", Vector3(0, AXIS + 1.0, 0))
	k.add(_sphere(0.07, 8), "lamp", Vector3(0, AXIS + 1.35, 0))


static func _gas_tank(k: Kit) -> void:
	# Yuksek basincli gaz tupleri: O2 icin beyaz, H2 icin gumus — dort kure.
	for i in 4:
		var x := -2.6 + (i % 2) * 5.2
		var z := -1.4 + (i / 2) * 2.8
		k.add(_sphere(1.25, 20), "hull" if i % 2 == 0 else "silver", Vector3(x * 0.6, AXIS, z))
	k.add(_box(Vector3(6.0, 0.25, 5.0)), "truss", Vector3(0, AXIS - 1.4, 0))
	k.add(_cyl(0.1, 5.4, 8), "steel", Vector3(0, AXIS + 0.9, 0), _HX)
	k.add(_cyl(0.1, 3.4, 8), "steel", Vector3(0, AXIS + 0.9, 0), _HZ)
	k.add(_torus(1.27, 0.06, 20), "red", Vector3(-1.56, AXIS, -1.4))
	k.add(_torus(1.27, 0.06, 20), "blue", Vector3(1.56, AXIS, 1.4))


static func _cryo_tank(k: Kit) -> void:
	# Kriyojenik depo: altin MLI kapli uc kapsul, kafes cerceve, kaynama tahliyesi.
	for z in [-2.75, 0.0, 2.75]:
		k.add(_capsule(1.25, 7.1, 20), "gold", Vector3(0, AXIS, z), _HX)
	for x in [-2.2, 2.2]:
		var y0 := AXIS - 1.45
		var y1 := AXIS + 1.45
		k.beam(Vector3(x, y0, -4.1), Vector3(x, y0, 4.1), 0.16)
		k.beam(Vector3(x, y1, -4.1), Vector3(x, y1, 4.1), 0.16)
		k.beam(Vector3(x, y0, -4.1), Vector3(x, y1, -4.1), 0.16)
		k.beam(Vector3(x, y0, 4.1), Vector3(x, y1, 4.1), 0.16)
	k.beam(Vector3(-2.2, AXIS + 1.45, 0), Vector3(2.2, AXIS + 1.45, 0), 0.16)
	k.add(_cyl(0.09, 6.0, 8), "steel", Vector3(3.6, AXIS + 1.3, 0), _HZ)
	for c in [Vector2(-2.2, -4.1), Vector2(2.2, 4.1), Vector2(-2.2, 4.1), Vector2(2.2, -4.1)]:
		k.add(_box(Vector3(0.5, 0.5, 0.5)), "dark", Vector3(c.x, AXIS + 1.6, c.y))
		k.add(_cyl(0.12, 0.3, 10, 0.0), "bell", Vector3(c.x, AXIS + 1.95, c.y))


static func _electrolyzer(k: Kit) -> void:
	k.add(_box(Vector3(6.4, 3.0, 4.6)), "hull", Vector3(0, AXIS, 0))
	_window_row(k, Vector3(0, AXIS + 0.4, 2.31), "z", 5, 1.1)
	_window_row(k, Vector3(0, AXIS + 0.4, -2.31), "z", 5, 1.1)
	for z in [-2.33, 2.33]:
		k.add(_box(Vector3(6.2, 0.1, 0.06)), "strip", Vector3(0, AXIS - 0.6, z))
	for i in 4:
		var x := -2.25 + i * 1.5
		k.add(_cyl(0.5, 1.9, 16), "steel", Vector3(x, AXIS + 2.45, -0.8))
		for j in 5:
			k.add(_cyl(0.53, 0.08, 16), "dark", Vector3(x, AXIS + 1.75 + j * 0.35, -0.8))
		k.add(_cyl(0.09, 1.2, 8), "steel", Vector3(x, AXIS + 2.0, 0.4), _HZ)
	k.add(_cyl(0.1, 6.0, 8), "steel", Vector3(0, AXIS + 2.6, 1.0), _HX)
	k.add(_sphere(0.95, 20), "hull", Vector3(-1.6, AXIS + 2.6, 1.4))
	k.add(_sphere(0.95, 20), "hull", Vector3(1.6, AXIS + 2.6, 1.4))
	k.add(_torus(0.96, 0.07, 20), "red", Vector3(-1.6, AXIS + 2.6, 1.4))
	k.add(_torus(0.96, 0.07, 20), "blue", Vector3(1.6, AXIS + 2.6, 1.4))
	for s in [-1.0, 1.0]:
		k.add(_cyl(1.0, 0.8, 20), "hull", Vector3(s * 3.5, AXIS, 0), _HX)
	k.add(_box(Vector3(0.05, 1.6, 3.6)), "rad", Vector3(0, AXIS + 4.1, -0.8))


static func _propellant_plant(k: Kit) -> void:
	# Yakit isleme: silindirik reaktor govdesi + sivilastirma kolonlari.
	k.add(_cyl(2.1, 6.0, 24), "hull", Vector3(0, AXIS, 0), _HX)
	for s in [-1.0, 1.0]:
		k.add(_sphere(2.1, 24, true), "hull", Vector3(s * 3.0, AXIS, 0), Vector3(0, 0, -s * PI / 2))
	for x in [-1.8, 0.0, 1.8]:
		k.add(_cyl(0.45, 3.0, 14), "silver", Vector3(x, AXIS + 3.0, -0.6))
		k.add(_torus(0.46, 0.05, 14), "dark", Vector3(x, AXIS + 3.6, -0.6))
	k.add(_cyl(0.1, 4.4, 8), "steel", Vector3(0, AXIS + 4.4, -0.6), _HX)
	k.add(_box(Vector3(1.4, 1.0, 1.0)), "dark", Vector3(0, AXIS + 2.2, 1.4))
	k.add(_torus(2.12, 0.08, 28), "gold", Vector3(-1.5, AXIS, 0), Vector3(0, 0, PI / 2))
	k.add(_torus(2.12, 0.08, 28), "gold", Vector3(1.5, AXIS, 0), Vector3(0, 0, PI / 2))
	k.add(_torus(2.13, 0.07, 28), "strip", Vector3(0, AXIS, 0), Vector3(0, 0, PI / 2))


static func _vent(k: Kit) -> void:
	k.add(_box(Vector3(1.4, 1.2, 1.4)), "hull", Vector3(0, AXIS, 0))
	k.add(_cyl(0.12, 3.0, 8), "steel", Vector3(0, AXIS + 0.6, 1.5), _HZ)
	k.add(_cyl(0.12, 0.6, 12, 0.35), "bell", Vector3(0, AXIS + 0.6, 3.2), _HZ)
	k.add(_sphere(0.6, 16), "hull", Vector3(0, AXIS + 1.0, -0.4))
	k.add(_torus(0.62, 0.05, 16), "red", Vector3(0, AXIS + 1.0, -0.4))


static func _o2_transfer(k: Kit) -> void:
	k.add(_box(Vector3(2.0, 1.4, 2.0)), "hull", Vector3(0, AXIS, 0))
	k.add(_sphere(1.0, 18), "hull", Vector3(0, AXIS + 1.6, 0))
	k.add(_torus(1.02, 0.06, 18), "blue", Vector3(0, AXIS + 1.6, 0))
	# Transfer bomu ve hortum makarasi
	k.truss(Vector3(0.8, AXIS + 0.4, 0), Vector3(4.2, AXIS + 0.4, 0), 0.5, 0.05)
	k.add(_cyl(0.5, 0.4, 16), "dark", Vector3(4.2, AXIS + 0.4, 0), _HZ)
	k.add(_cyl(0.18, 0.6, 10, 0.08), "steel", Vector3(4.6, AXIS + 0.4, 0), _HX)


static func _thruster(k: Kit) -> void:
	# Itici blogu: yakit tanki + dort motor canlari, kuyruk yonune bakar.
	k.add(_box(Vector3(2.4, 2.0, 2.4)), "fabric", Vector3(0, AXIS, 0))
	k.add(_capsule(0.8, 2.8, 16), "silver", Vector3(0, AXIS + 0.2, -0.4), _HX)
	for c in [Vector2(-0.7, -0.6), Vector2(0.7, -0.6), Vector2(-0.7, 0.6), Vector2(0.7, 0.6)]:
		k.add(_cyl(0.18, 1.2, 14, 0.55), "bell", Vector3(c.x, AXIS + c.y * 0.9, 1.8), _HZ)
		k.add(_cyl(0.15, 0.3, 10), "dark", Vector3(c.x, AXIS + c.y * 0.9, 1.15), _HZ)
	k.add(_sphere(0.07, 8), "red", Vector3(1.2, AXIS + 1.1, 0))


static func _fuel_arm(k: Kit) -> void:
	# Yakit ikmal kolu: dondurulebilir bom + yanasan musteri arac icin ikmal agzi.
	k.add(_box(Vector3(1.8, 1.4, 1.8)), "hull", Vector3(0, AXIS, 0))
	k.add(_capsule(0.7, 3.0, 16), "gold", Vector3(0, AXIS + 1.3, 0), _HX)
	var sh := Vector3(0.6, AXIS + 0.9, 0.9)
	var el := Vector3(2.4, AXIS + 2.6, 2.0)
	var wr := Vector3(3.8, AXIS + 1.2, 2.8)
	k.add(_sphere(0.3, 12), "steel", sh)
	k.beam(sh, el, 0.26, "hull")
	k.add(_sphere(0.28, 12), "steel", el)
	k.beam(el, wr, 0.22, "hull")
	k.add(_cyl(0.3, 0.6, 12, 0.15), "dark", wr)
	k.add(_sphere(0.07, 8), "lamp", wr + Vector3(0, 0.4, 0))


static func _tug(k: Kit) -> void:
	# Yorunge romorkoru: kisa govdeli arac, kanatcik paneller ve tek ana motor.
	k.add(_box(Vector3(1.0, 1.0, 1.0)), "dark", Vector3(0, AXIS, 0))
	k.add(_cyl(1.1, 2.6, 20), "hull", Vector3(0, AXIS, -1.6), _HZ)
	k.add(_capsule(1.0, 2.4, 16), "gold", Vector3(0, AXIS, 0.9), _HZ)
	k.add(_cyl(0.35, 1.2, 16, 0.85), "bell", Vector3(0, AXIS, 2.8), _HZ)
	for s in [-1.0, 1.0]:
		k.add(_box(Vector3(3.0, 0.05, 1.5)), "solar", Vector3(s * 2.6, AXIS, -1.6))
		k.beam(Vector3(s * 1.1, AXIS, -1.6), Vector3(s * 1.2, AXIS, -1.6), 0.12, "steel")
	k.add(_sphere(0.07, 8), "red", Vector3(-1.1, AXIS + 0.6, -2.6))
	k.add(_sphere(0.07, 8), "green", Vector3(1.1, AXIS + 0.6, -2.6))


static func _assembler(k: Kit) -> void:
	var a := 4.0
	var y0 := AXIS - 2.2
	var y1 := AXIS + 4.2
	var cs := [Vector2(-a, -a), Vector2(a, -a), Vector2(a, a), Vector2(-a, a)]
	for i in 4:
		var c0: Vector2 = cs[i]
		var c1: Vector2 = cs[(i + 1) % 4]
		k.beam(Vector3(c0.x, y0, c0.y), Vector3(c1.x, y0, c1.y), 0.22)
		k.beam(Vector3(c0.x, y1, c0.y), Vector3(c1.x, y1, c1.y), 0.22)
		k.beam(Vector3(c0.x, y0, c0.y), Vector3(c0.x, y1, c0.y), 0.22)
		if i % 2 == 0:
			k.beam(Vector3(c0.x, y0, c0.y), Vector3(c1.x, y1, c1.y), 0.12)
	k.beam(Vector3(-a, y1, 0), Vector3(a, y1, 0), 0.25, "steel")
	# Yapim halindeki govde: acik silindir + halkalar + motor cani
	k.add(_cyl(1.6, 4.2, 24), "silver", Vector3(0.2, AXIS, 0), _HX)
	for x in [-1.9, -0.6, 0.7, 2.0]:
		k.add(_torus(1.6, 0.08, 24), "steel", Vector3(x, AXIS, 0), Vector3(0, 0, PI / 2))
	k.add(_cyl(0.3, 1.8, 20, 1.2), "bell", Vector3(-3.0, AXIS, 0), Vector3(0, 0, -PI / 2))
	k.add(_sphere(1.6, 20, true), "hull", Vector3(2.3, AXIS, 0), Vector3(0, 0, -PI / 2))
	var sh := Vector3(1.5, y1, 0)
	var el := Vector3(2.6, AXIS + 3.6, 1.6)
	var wr := Vector3(1.0, AXIS + 1.9, 1.4)
	k.add(_sphere(0.32, 12), "steel", sh)
	k.beam(sh, el, 0.28, "hull")
	k.add(_sphere(0.3, 12), "steel", el)
	k.beam(el, wr, 0.24, "hull")
	k.add(_cyl(0.25, 0.5, 12), "dark", wr)
	for c in cs:
		k.add(_box(Vector3(0.3, 0.2, 0.3)), "lamp", Vector3(c.x, y1 + 0.2, c.y))


## Yasam birimi: sisirilebilir kumas govde (BEAM/B330 benzeri), celik perde
## halkalari, yanlarda kapaklar. Pencerelerden sicak isik: icerde insan var.
static func _habitat(k: Kit) -> void:
	k.add(_cyl(2.4, 4.0, 32), "fabric", Vector3(0, AXIS, 0), _HZ)
	for s in [-1.0, 1.0]:
		k.add(_sphere(2.4, 28, true), "fabric", Vector3(0, AXIS, s * 2.0), Vector3(s * PI / 2, 0, 0))
		k.add(_torus(2.42, 0.13, 32), "steel", Vector3(0, AXIS, s * 2.0), Vector3(PI / 2, 0, 0))
		if _big:
			continue
		k.add(_cyl(1.0, 1.4, 20), "hull", Vector3(s * 2.8, AXIS, 0), _HX)
		k.add(_torus(1.05, 0.12), "steel", Vector3(s * 3.45, AXIS, 0), Vector3(0, 0, PI / 2))
		# Uc kapaklari: dok/baglanti tuneli buraya oturur.
		k.add(_cyl(0.9, 0.5, 20), "hull", Vector3(0, AXIS, s * 4.3), _HZ)
		k.add(_torus(1.0, 0.11), "steel", Vector3(0, AXIS, s * 4.55), Vector3(PI / 2, 0, 0))
	# MMOD kayislari: kumasi saran ince seritler.
	for z in [-1.0, 0.0, 1.0]:
		k.add(_torus(2.41, 0.04, 32), "back", Vector3(0, AXIS, z), Vector3(PI / 2, 0, 0))
	# Pencere sirasi: koyu cam, ortasinda yasam isigi.
	# Gece yanar (BaseView._apply_daylight); gunduz koyu cam.
	for z in [-1.3, 0.0, 1.3]:
		_porthole(k, 2.4, 0.4, z, 0.34)
		for phi in [1.25, -1.25]:
			_porthole(k, 2.4, phi, z, 0.3)
	for z in [-0.65, 0.65]:
		_strip_ring(k, 2.4, z)
	# Yasam destek radyatoru ve durum lambasi.
	k.truss(Vector3(-1.4, AXIS + 1.9, 0), Vector3(-1.4, AXIS + 3.6, 0), 0.4, 0.05)
	k.add(_box(Vector3(0.05, 1.4, 3.2)), "rad", Vector3(-1.4, AXIS + 4.1, 0))
	k.add(_sphere(0.09, 8), "green", Vector3(2.0, AXIS + 1.4, 0))


## Radyasyon siginagi: kalin regolit torbalariyla ortulu alcak kubbe; dort yone
## kapakli giris tuneli. Kubbe asteroitten kazilan toprakla kaplanir (docs/12 W12).
static func _shelter(k: Kit) -> void:
	k.add(_cyl(3.3, 0.9, 32), "regolith", Vector3(0, AXIS - 1.55, 0))
	k.add(_sphere(3.2, 28, true), "regolith", Vector3(0, AXIS - 1.1, 0))
	# Torba siralari: kubbeyi kademe kademe saran kalin halkalar.
	k.add(_torus(3.15, 0.42, 32), "regolith", Vector3(0, AXIS - 0.95, 0))
	k.add(_torus(2.5, 0.34, 28), "regolith", Vector3(0, AXIS + 0.95, 0))
	for i in 4:
		var dir := Vector3(1, 0, 0).rotated(Vector3.UP, i * PI / 2)
		var basis := Basis(Vector3.UP, i * PI / 2) * Basis.from_euler(_HX)
		# Giris tuneli de torbayla ortulu; yalnizca kapak ucu acikta.
		k.add(_cyl(1.35, 1.6, 20), "regolith", Vector3(0, AXIS, 0) + dir * 3.3, Vector3.ZERO, basis)
		k.add(_cyl(1.0, 0.6, 20), "hull", Vector3(0, AXIS, 0) + dir * 4.3, Vector3.ZERO, basis)
		k.add(_torus(1.05, 0.12), "steel", Vector3(0, AXIS, 0) + dir * 4.55, Vector3.ZERO,
			Basis(Vector3.UP, i * PI / 2) * Basis.from_euler(Vector3(0, 0, PI / 2)))
		k.add(_sphere(0.08, 8), "lamp", Vector3(0, AXIS + 1.25, 0) + dir * 4.2)
	# Dozimetre diregi ve uyari lambasi.
	k.add(_cyl(0.08, 1.6, 8), "steel", Vector3(0, AXIS + 2.9, 0))
	k.add(_box(Vector3(0.5, 0.35, 0.5)), "dark", Vector3(0, AXIS + 3.8, 0))
	k.add(_sphere(0.1, 8), "red", Vector3(0, AXIS + 4.1, 0))


## Kucuk bakim robotu: govde, gorus lambasi, sirtinda batarya, dort bacak.
static func _mini_robot(k: Kit, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	k.add(_sphere(0.45, 14), "hull", at + Vector3(0, 0.75, 0))
	k.add(_box(Vector3(0.5, 0.32, 0.36)), "gold", at + b * Vector3(0, 1.05, 0.3), Vector3.ZERO, b)
	k.add(_sphere(0.1, 8), "lamp", at + b * Vector3(0, 0.85, -0.42))
	for i in 4:
		var d := b * Vector3(1, 0, 0).rotated(Vector3.UP, PI / 4 + i * PI / 2)
		var knee := at + d * 0.65 + Vector3(0, 0.95, 0)
		k.beam(at + Vector3(0, 0.7, 0) + d * 0.3, knee, 0.08, "steel")
		k.beam(knee, at + d * 0.85 + Vector3(0, 0.1, 0), 0.07, "steel")


## Robot istasyonu: palet uzerinde imalat blogu ve kolu, koselerde sarj
## besikleri. Robotlar ayri cizilir (base_view WorkCrew): besiklerden kalkar.
static func _robot_station(k: Kit) -> void:
	var y0 := AXIS - 1.6
	k.add(_box(Vector3(7.6, 0.3, 7.6)), "truss", Vector3(0, y0, 0))
	k.add(_box(Vector3(3.2, 2.6, 3.2)), "hull", Vector3(0, y0 + 1.45, 0))
	k.add(_box(Vector3(3.3, 0.25, 3.3)), "steel", Vector3(0, y0 + 2.8, 0))
	_window_row(k, Vector3(1.61, y0 + 1.9, 0), "x", 3, 0.9, Vector2(0.5, 0.35))
	_window_row(k, Vector3(-1.61, y0 + 1.9, 0), "x", 3, 0.9, Vector2(0.5, 0.35))
	k.add(_box(Vector3(3.26, 0.08, 3.26)), "strip", Vector3(0, y0 + 2.6, 0))
	# On yuzdeki cikis kapisi ve isigi.
	k.add(_box(Vector3(1.6, 1.4, 0.1)), "dark", Vector3(0, y0 + 1.0, 1.62))
	k.add(_box(Vector3(1.6, 0.08, 0.12)), "lamp", Vector3(0, y0 + 1.8, 1.64))
	# Imalat kolu.
	var sh := Vector3(-0.8, y0 + 3.1, -0.8)
	var el := Vector3(-0.2, y0 + 4.6, 0.6)
	var wr := Vector3(0.9, y0 + 3.7, 1.2)
	k.add(_sphere(0.3, 12), "steel", sh)
	k.beam(sh, el, 0.24, "hull")
	k.add(_sphere(0.26, 12), "steel", el)
	k.beam(el, wr, 0.2, "hull")
	k.add(_cyl(0.2, 0.4, 12), "dark", wr)
	var corners := [Vector2(-2.7, -2.7), Vector2(2.7, -2.7), Vector2(2.7, 2.7), Vector2(-2.7, 2.7)]
	for i in 4:
		var c: Vector2 = corners[i]
		var base := Vector3(c.x, y0 + 0.15, c.y)
		k.add(_cyl(0.85, 0.25, 20), "dark", base + Vector3(0, 0.12, 0))
		k.add(_torus(0.85, 0.05, 20), "green" if i == 1 else "steel", base + Vector3(0, 0.26, 0))
		# Sarj diregi.
		var post := base + Vector3(c.x, 0, c.y).normalized() * 0.95
		k.add(_cyl(0.1, 1.6, 8), "steel", post + Vector3(0, 0.8, 0))
		k.add(_box(Vector3(0.3, 0.3, 0.3)), "dark", post + Vector3(0, 1.6, 0))
	k.add(_cyl(0.07, 2.0, 8), "steel", Vector3(1.2, y0 + 3.9, -1.2))
	k.add(_cyl(0.55, 0.08, 16, 0.2), "dish", Vector3(1.2, y0 + 5.0, -1.2), Vector3(0.5, 0, 0))


## Insaat kizagi: alcak bir taban cercevesi, dort koseden yukselen kenetleme
## kollari ve ortada bos besik. Bolge yonu her yone olabildigi icin simetrik.
static func _slipway(k: Kit) -> void:
	var a := 4.2
	var y0 := AXIS - 1.6
	var cs := [Vector2(-a, -a), Vector2(a, -a), Vector2(a, a), Vector2(-a, a)]
	for i in 4:
		var c0: Vector2 = cs[i]
		var c1: Vector2 = cs[(i + 1) % 4]
		k.beam(Vector3(c0.x, y0, c0.y), Vector3(c1.x, y0, c1.y), 0.28, "steel")
		k.beam(Vector3(c0.x * 0.55, y0, c0.y * 0.55), Vector3(c1.x * 0.55, y0, c1.y * 0.55), 0.16)
		# Kenetleme kolu: kose -> icerde yukarida, ucunda kiskac.
		var top := Vector3(c0.x * 0.45, AXIS + 2.6, c0.y * 0.45)
		k.beam(Vector3(c0.x, y0, c0.y), Vector3(c0.x, AXIS + 1.2, c0.y), 0.22)
		k.beam(Vector3(c0.x, AXIS + 1.2, c0.y), top, 0.18, "hull")
		k.add(_sphere(0.3, 12), "steel", Vector3(c0.x, AXIS + 1.2, c0.y))
		k.add(_box(Vector3(0.6, 0.35, 0.6)), "dark", top)
		k.add(_box(Vector3(0.3, 0.2, 0.3)), "lamp", Vector3(c0.x, y0 + 0.3, c0.y))
	# Besik: iki capraz ray, ortada baglanti gobegi.
	k.beam(Vector3(-a, y0 + 0.25, 0), Vector3(a, y0 + 0.25, 0), 0.2, "silver")
	k.beam(Vector3(0, y0 + 0.25, -a), Vector3(0, y0 + 0.25, a), 0.2, "silver")
	k.add(_cyl(0.9, 0.5, 20), "dark", Vector3(0, y0 + 0.45, 0))


## ARGE cekirdegi: uzun basincli laboratuvar govdesi, mavi bilim kusagi, sirtta
## deney raflari ve iletisim canagi; dort yone kapi.
static func _rd_core(k: Kit) -> void:
	k.add(_cyl(2.2, 6.0, 32), "hull", Vector3(0, AXIS, 0), _HZ)
	for s in [-1.0, 1.0]:
		k.add(_sphere(2.2, 28, true), "hull", Vector3(0, AXIS, s * 3.0), Vector3(s * PI / 2, 0, 0))
		k.add(_torus(2.22, 0.12, 32), "steel", Vector3(0, AXIS, s * 3.0), Vector3(PI / 2, 0, 0))
		k.add(_cyl(0.9, 0.5, 20), "hull", Vector3(0, AXIS, s * 4.6), _HZ)
		k.add(_torus(1.0, 0.11), "steel", Vector3(0, AXIS, s * 4.85), Vector3(PI / 2, 0, 0))
		k.add(_cyl(1.0, 1.6, 20), "hull", Vector3(s * 2.8, AXIS, 0), _HX)
		k.add(_torus(1.05, 0.12), "steel", Vector3(s * 3.55, AXIS, 0), Vector3(0, 0, PI / 2))
	for z in [-1.6, 1.6]:
		k.add(_torus(2.23, 0.16, 32), "blue", Vector3(0, AXIS, z), Vector3(PI / 2, 0, 0))
	for z in [-2.2, -0.8, 0.8, 2.2]:
		for phi in [1.2, -1.2]:
			_porthole(k, 2.2, phi, z, 0.28)
	_strip_ring(k, 2.2, 0.0)
	# Sirttaki deney raflari: altin MLI kapli kutular.
	for z in [-1.9, -0.6, 0.7, 2.0]:
		k.add(_box(Vector3(1.2, 0.6, 1.0)), "gold", Vector3(-0.7, AXIS + 2.3, z))
	k.add(_box(Vector3(0.9, 0.5, 2.4)), "dark", Vector3(0.9, AXIS + 2.25, 0.6))
	# Iletisim canagi.
	k.add(_cyl(0.07, 1.4, 8), "steel", Vector3(0.9, AXIS + 3.1, -1.7))
	k.add(_cyl(0.75, 0.25, 20, 0.15), "dish", Vector3(0.9, AXIS + 3.9, -1.7), Vector3(0.5, 0, 0))
	k.add(_sphere(0.09, 8), "green", Vector3(-1.6, AXIS + 1.6, 2.6))
	k.add(_sphere(0.09, 8), "lamp", Vector3(1.6, AXIS + 1.6, -2.6))


## Basincli laboratuvar eklentisi: kisa govde, mavi kusak, ustte alana ozgu
## donanim (firin, eldivenli kutu, akiskan bobinleri, sera kubbesi).
static func _lab(k: Kit, def_id: String) -> void:
	k.add(_cyl(1.9, 3.8, 28), "hull", Vector3(0, AXIS, 0), _HZ)
	for s in [-1.0, 1.0]:
		k.add(_sphere(1.9, 24, true), "hull", Vector3(0, AXIS, s * 1.9), Vector3(s * PI / 2, 0, 0))
		k.add(_cyl(0.9, 0.5, 20), "hull", Vector3(0, AXIS, s * 3.4), _HZ)
		k.add(_torus(1.0, 0.11), "steel", Vector3(0, AXIS, s * 3.65), Vector3(PI / 2, 0, 0))
		k.add(_cyl(0.95, 1.2, 20), "hull", Vector3(s * 2.4, AXIS, 0), _HX)
		k.add(_torus(1.0, 0.11), "steel", Vector3(s * 3.0, AXIS, 0), Vector3(0, 0, PI / 2))
	k.add(_torus(1.92, 0.14, 28), "blue", Vector3(0, AXIS, 0), Vector3(PI / 2, 0, 0))
	for z in [-1.1, 1.1]:
		for phi in [1.15, -1.15]:
			_porthole(k, 1.9, phi, z, 0.26)
		_strip_ring(k, 1.9, z * 1.45)
	var top := Vector3(0, AXIS + 1.85, 0)
	match def_id:
		"lab_materials":
			# Levitasyon firini: koyu kutu, kizgin halka, altin kapak.
			k.add(_box(Vector3(1.4, 1.0, 1.4)), "dark", top + Vector3(0, 0.5, 0))
			k.add(_torus(0.45, 0.1, 20), "orange", top + Vector3(0, 1.05, 0))
			k.add(_cyl(0.35, 0.5, 16), "gold", top + Vector3(0, 1.3, 0))
			k.add(_box(Vector3(0.05, 1.0, 1.8)), "rad", top + Vector3(-1.2, 0.6, 0))
		"lab_process":
			# Eldivenli deney kutusu: cam on yuz, yanlarda gaz hatlari.
			k.add(_box(Vector3(1.8, 1.0, 1.2)), "hull", top + Vector3(0, 0.5, 0))
			k.add(_box(Vector3(1.4, 0.7, 0.06)), "win", top + Vector3(0, 0.55, 0.62))
			for x in [-0.5, 0.5]:
				k.add(_torus(0.16, 0.05, 12), "dark", top + Vector3(x, 0.45, 0.66), Vector3(PI / 2, 0, 0))
			for x in [-1.1, 1.1]:
				k.beam(top + Vector3(x, 0.1, -0.5), top + Vector3(x, 0.1, 0.9), 0.07, "steel")
				k.add(_capsule(0.22, 0.9, 12), "silver", top + Vector3(x, 0.4, -0.9))
		"lab_fluids":
			# Akiskan rafi: ust uste bobinler ve gosterge lambalari.
			k.add(_box(Vector3(1.0, 1.2, 1.6)), "hull", top + Vector3(0, 0.6, 0))
			for i in 3:
				k.add(_torus(0.35, 0.07, 16), "steel", top + Vector3(0.75, 0.3 + i * 0.35, 0), Vector3(0, 0, PI / 2))
			k.add(_sphere(0.08, 8), "blue", top + Vector3(-0.55, 1.0, 0.5))
			k.add(_sphere(0.08, 8), "green", top + Vector3(-0.55, 1.0, -0.5))
		_:
			# Biyoloji: cam sera kubbesi, icinde yesil isik.
			k.add(_cyl(1.0, 0.3, 24), "steel", top + Vector3(0, 0.1, 0))
			k.add(_sphere(0.95, 20, true), "win", top + Vector3(0, 0.25, 0))
			k.add(_sphere(0.35, 12), "green", top + Vector3(0, 0.45, 0))
	k.add(_sphere(0.08, 8), "lamp", Vector3(1.4, AXIS + 1.2, 1.4))


## Dis platform eklentisi: kafes ustunde guverte ve alana ozgu donanim.
static func _platform_lab(k: Kit, def_id: String) -> void:
	k.add(_box(Vector3(4.6, 0.3, 4.6)), "truss", Vector3(0, AXIS - 0.6, 0))
	k.add(_box(Vector3(4.2, 0.08, 4.2)), "dark", Vector3(0, AXIS - 0.41, 0))
	k.truss(Vector3(-2.2, AXIS - 0.75, 0), Vector3(2.2, AXIS - 0.75, 0), 0.8, 0.07)
	k.add(_torus(0.3, 0.07, 12), "blue", Vector3(2.0, AXIS - 0.3, 2.0))
	var deck := Vector3(0, AXIS - 0.35, 0)
	match def_id:
		"lab_power":
			# Yuksek gerilim: iki direk, aralarinda bobin, kirmizi uyari lambasi.
			for x in [-1.2, 1.2]:
				k.add(_cyl(0.12, 2.6, 10), "steel", deck + Vector3(x, 1.3, 0))
				for i in 3:
					k.add(_torus(0.28, 0.07, 14), "dish", deck + Vector3(x, 0.7 + i * 0.6, 0))
			k.add(_cyl(0.5, 1.0, 20), "gold", deck + Vector3(0, 1.8, 0), _HX)
			k.beam(deck + Vector3(-1.2, 2.6, 0), deck + Vector3(1.2, 2.6, 0), 0.05, "steel")
			k.add(_sphere(0.1, 8), "red", deck + Vector3(0, 2.8, 0))
		"lab_propulsion":
			# Ateşleme tezgahi: kafes cerceve, icinde asili motor.
			k.truss(deck + Vector3(-1.4, 0, 0), deck + Vector3(-1.4, 2.8, 0), 0.5, 0.06)
			k.truss(deck + Vector3(1.4, 0, 0), deck + Vector3(1.4, 2.8, 0), 0.5, 0.06)
			k.beam(deck + Vector3(-1.4, 2.8, 0), deck + Vector3(1.4, 2.8, 0), 0.12, "steel")
			k.add(_capsule(0.45, 1.2, 14), "silver", deck + Vector3(0, 2.2, 0))
			k.add(_cyl(0.25, 1.0, 16, 0.6), "bell", deck + Vector3(0, 1.2, 0), Vector3(PI, 0, 0))
			k.add(_capsule(0.3, 1.0, 12), "gold", deck + Vector3(1.0, 0.4, -1.4), _HX)
		"observatory":
			# Teleskop: egik tup, gunes perdesi; yaninda kucuk koruma kubbesi.
			var b := Basis.from_euler(Vector3(0.45, 0, 0.25))
			var mid := deck + Vector3(0, 2.0, 0)
			k.add(_cyl(0.2, 1.2, 10), "steel", deck + Vector3(0, 0.6, 0))
			k.add(_box(Vector3(0.7, 0.5, 0.7)), "dark", deck + Vector3(0, 1.2, 0))
			k.add(_cyl(0.5, 2.4, 24), "dish", mid, Vector3.ZERO, b)
			k.add(_cyl(0.56, 0.3, 24), "dark", mid + b * Vector3(0, 1.25, 0), Vector3.ZERO, b)
			k.add(_torus(0.52, 0.06, 20), "steel", mid + b * Vector3(0, -0.5, 0), Vector3.ZERO, b)
			k.add(_sphere(0.8, 18, true), "hull", deck + Vector3(-1.4, 0.0, -1.3))
			k.add(_box(Vector3(0.9, 0.05, 0.6)), "solar", deck + Vector3(1.4, 0.2, -1.4))
		_:
			# Dis deney platformu: orneklerin dizildigi tepsiler ve kapaklar.
			var mats := ["solar", "gold", "dark", "silver", "orange", "dish"]
			for i in 6:
				var x := -1.3 + (i % 3) * 1.3
				var z := -0.8 + (i / 3) * 1.6
				k.add(_box(Vector3(1.1, 0.14, 1.3)), "steel", deck + Vector3(x, 0.12, z))
				k.add(_box(Vector3(0.9, 0.1, 1.1)), mats[i], deck + Vector3(x, 0.24, z))
			k.beam(deck + Vector3(-2.0, 0.1, 0), deck + Vector3(-2.0, 1.6, 0), 0.08, "steel")
			k.add(_box(Vector3(0.4, 0.3, 0.4)), "dark", deck + Vector3(-2.0, 1.7, 0))
			k.add(_sphere(0.07, 8), "green", deck + Vector3(-2.0, 1.95, 0))


static func _generic(k: Kit) -> void:
	k.add(_box(Vector3(4.0, 2.6, 4.0)), "hull", Vector3(0, AXIS, 0))
	k.add(_box(Vector3(1.0, 1.0, 1.0)), "dark", Vector3(0, AXIS + 1.8, 0))
	_window_row(k, Vector3(0, AXIS + 0.3, 2.01), "z", 3, 1.1)
	k.add(_box(Vector3(4.04, 0.08, 4.04)), "strip", Vector3(0, AXIS - 0.7, 0))


# ------------------------------------------------------------ baglantilar ---

## Iki komsu hucre arasindaki baglanti agi, X ekseni boyunca, merkezden merkeze.
## Basincli: icinden gecilebilen tunel. Degilse: kafes + tesisat borusu.
static func link_mesh(pressurized: bool) -> ArrayMesh:
	var key := "p" if pressurized else "t"
	if not _link_meshes.has(key):
		var k := Kit.new("link:" + key)
		var a := Vector3(-CELL * 0.5, AXIS, 0)
		var b := Vector3(CELL * 0.5, AXIS, 0)
		if pressurized:
			k.add(_cyl(0.95, CELL, 20), "hull", Vector3(0, AXIS, 0), _HX)
			for f in [-0.15, 0.15]:
				k.add(_torus(0.97, 0.07, 20), "steel", Vector3(f * CELL, AXIS, 0), Vector3(0, 0, PI / 2))
		else:
			k.truss(a, b, 1.1, 0.1)
			k.beam(a + Vector3(0, 0.75, 0), b + Vector3(0, 0.75, 0), 0.12, "steel")
		_link_meshes[key] = k.commit()
	return _link_meshes[key]


# ------------------------------------------------------------ kaziyici ---
# Regolit kaziyici 4x4 hucre kaplar (Sim.foot_rect). Yerel cerceve: modul
# hucresi orijinde, alan -Z yonune uzar (z +5 .. -35), eni x -15 .. +25.
# Istasyon duzlemi y=0, asteroit yuzeyi DIG_GROUND'da (BaseView._rock).

const DIG_GROUND := -7.0
## Rampa: guverteden (z DIG_RAMP_TOP) yuzeye (z DIG_RAMP_FOOT) iner; ortasi x DIG_RAMP_X.
const DIG_RAMP_X := 5.0
const DIG_RAMP_TOP := -14.0
const DIG_RAMP_FOOT := -29.0
const DIG_PIT := -33.0               ## kazi aracinin yuzeyde durdugu uc
## Robot kollarin ve isikli kulelerin yerleri (hareketli parcalar BaseView'da).
const DIG_ARMS: Array[Vector3] = [Vector3(-7.0, 0.0, -10.0), Vector3(17.0, 0.0, -10.0)]
const DIG_LAMPS: Array = [
	[Vector3(-13.0, 15.6, -32.0), "red"], [Vector3(23.0, 13.6, -32.0), "red"],
	[Vector3(23.0, 11.6, 2.0), "green"], [Vector3(-13.0, 9.6, 2.0), "lamp"],
	[Vector3(-13.0, 7.0, -32.0), "lamp"], [Vector3(23.0, 7.0, -32.0), "lamp"],
]


static func _digger(k: Kit) -> void:
	var g := DIG_GROUND
	# Bas birim (ussun bagli oldugu hucre): kontrol ve kirici.
	k.add(_box(Vector3(6.4, 4.2, 6.4)), "hull", Vector3(0, AXIS, 0))
	k.add(_box(Vector3(6.8, 0.4, 6.8)), "steel", Vector3(0, AXIS + 2.2, 0))
	k.add(_cyl(1.0, 1.4, 16), "hull", Vector3(0, AXIS, 3.6), _HZ)
	k.add(_torus(1.03, 0.1), "steel", Vector3(0, AXIS, 4.3), Vector3(PI / 2, 0, 0))
	for x in [-2.0, 0.0, 2.0]:
		k.add(_box(Vector3(1.2, 0.5, 0.1)), "win", Vector3(x, AXIS + 1.2, -3.25))
	k.add(_cyl(0.9, 0.12, 20, 0.3), "dish", Vector3(2.0, AXIS + 3.0, 2.0), Vector3(0.5, 0, 0))
	# Kirici huni: konveyorun ucu.
	k.add(_cyl(2.4, 3.0, 16, 1.0), "orange", Vector3(0, AXIS + 4.0, -5.5), Vector3(PI, 0, 0))
	k.add(_torus(2.4, 0.12), "steel", Vector3(0, AXIS + 5.5, -5.5))
	# Guverte: 40x40 m kafes cerceve, arka yarisi kapali levha; onde rampa agzi.
	var x0 := -14.5
	var x1 := 24.5
	var z0 := 4.5
	var z1 := -34.5
	for z in [z0, -5.0, -14.5, -24.5, z1]:
		k.beam(Vector3(x0, 0, z), Vector3(x1, 0, z), 0.5)
	for x in [x0, -5.0, 0.5, 9.5, 15.0, x1]:
		k.beam(Vector3(x, 0, z0), Vector3(x, 0, z1), 0.5)
	for cx in [-9.75, 9.75 + 10.0]:
		for cz in [-0.25, -9.75]:
			k.add(_box(Vector3(9.4, 0.25, 9.4)), "dark", Vector3(cx, -0.1, cz))
	k.add(_box(Vector3(9.4, 0.25, 9.4)), "dark", Vector3(-9.75, -0.1, -19.5))
	k.add(_box(Vector3(9.4, 0.25, 9.4)), "dark", Vector3(19.75, -0.1, -19.5))
	k.add(_box(Vector3(9.4, 0.25, 9.4)), "dark", Vector3(19.75, -0.1, -29.5))
	# Korkuluk: guverte kenarinda ince ray.
	for e in [[Vector3(x0, 1.1, z0), Vector3(x1, 1.1, z0)], [Vector3(x0, 1.1, z0), Vector3(x0, 1.1, z1)],
			[Vector3(x1, 1.1, z0), Vector3(x1, 1.1, z1)]]:
		k.beam(e[0], e[1], 0.08, "steel")
	for x in range(-14, 25, 4):
		k.beam(Vector3(x + 0.5, 0, z0), Vector3(x + 0.5, 1.1, z0), 0.06, "steel")
	# Ayaklar: guverteden yuzeye, tabanlari genis pabuc.
	for p in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1),
			Vector2(x0, -14.5), Vector2(x1, -14.5), Vector2(0.5, z1), Vector2(15.0, z1)]:
		k.beam(Vector3(p.x, 0, p.y), Vector3(p.x, g, p.y), 0.6)
		k.add(_cyl(1.1, 0.35, 12), "dark", Vector3(p.x, g + 0.17, p.y))
		k.beam(Vector3(p.x, -0.5, p.y), Vector3(p.x + signf(5.0 - p.x) * 3.0, g + 0.3, p.y), 0.25)
	# Rampa: guverteden yuzeye inen egik levha ve uzerinde iki ray.
	var top := Vector3(DIG_RAMP_X, 0.0, DIG_RAMP_TOP)
	var foot := Vector3(DIG_RAMP_X, g + 0.15, DIG_RAMP_FOOT)
	var run := top - foot
	var tilt := -atan2(run.y, absf(run.z))
	k.add(_box(Vector3(8.0, 0.3, run.length())), "steel", (top + foot) * 0.5, Vector3(tilt, 0, 0))
	for s in [-2.6, 2.6]:
		k.beam(top + Vector3(s, 0.35, 0), foot + Vector3(s, 0.35, 0), 0.22, "silver")
		k.beam(foot + Vector3(s, 0.35, 0), Vector3(DIG_RAMP_X + s, g + 0.35, DIG_PIT - 2.0), 0.22, "silver")
		k.beam(top + Vector3(s * 1.55, 1.2, 0), foot + Vector3(s * 1.55, 1.2, 0), 0.07, "steel")
	for i in 14:
		var t := float(i) / 13.0
		var p := top.lerp(foot, t)
		k.add(_box(Vector3(6.4, 0.18, 0.4)), "dark", p + Vector3(0, 0.22, 0), Vector3(tilt, 0, 0))
	for z in range(int(DIG_RAMP_FOOT) - 1, int(DIG_PIT) - 2, -1):
		k.add(_box(Vector3(6.4, 0.18, 0.4)), "dark", Vector3(DIG_RAMP_X, g + 0.2, z))
	# Kazi cukuru ve regolit yiginlari (yuzeyde).
	k.add(_cyl(5.5, 0.12, 24), "dark", Vector3(DIG_RAMP_X, g + 0.05, DIG_PIT - 1.0))
	k.add(_sphere(3.2, 16, true), "regolith", Vector3(-6.0, g, -28.0))
	k.add(_sphere(2.2, 12, true), "regolith", Vector3(-9.5, g, -24.0))
	k.add(_sphere(2.6, 12, true), "regolith", Vector3(16.5, g, -31.0))
	# Konveyor: rampanin ustunden huniye kapali bant.
	var c0 := Vector3(DIG_RAMP_X + 3.6, 0.4, DIG_RAMP_TOP + 1.0)
	var c1 := Vector3(1.8, AXIS + 5.2, -5.5)
	k.beam(c0, c1, 1.1, "orange")
	k.beam(c0 + Vector3(0, -0.8, 0), c1 + Vector3(0, -0.8, 0), 0.2, "steel")
	k.beam(c0, Vector3(c0.x, 0, c0.z), 0.3)
	k.beam((c0 + c1) * 0.5 + Vector3(0, -0.6, 0), Vector3((c0.x + c1.x) * 0.5, 0, (c0.z + c1.z) * 0.5), 0.3)
	k.beam(Vector3(DIG_RAMP_X + 3.6, g + 0.5, DIG_PIT), c0, 0.9, "orange")
	# Isikli kuleler: kafes direkler, tepede lamba yuvasi (lamba BaseView'da yanar).
	for t in [[Vector3(-13.0, 0, -32.0), 15.0], [Vector3(23.0, 0, -32.0), 13.0],
			[Vector3(23.0, 0, 2.0), 11.0], [Vector3(-13.0, 0, 2.0), 9.0]]:
		var b: Vector3 = t[0]
		var h: float = t[1]
		k.truss(b + Vector3(0, g, 0), b + Vector3(0, h, 0), 1.2, 0.08)
		k.add(_box(Vector3(1.6, 0.25, 1.6)), "steel", b + Vector3(0, h, 0))
		k.add(_cyl(0.3, 0.3, 10), "dark", b + Vector3(0, h + 0.3, 0))
		k.add(_box(Vector3(1.3, 0.12, 1.3)), "steel", b + Vector3(0, 7.0 - 0.6, 0))
	k.add(_cyl(1.2, 0.1, 20, 0.4), "dish", Vector3(23.0, 14.6, -32.0), Vector3(0.4, 0, 0.3))
	# Ince merdivenler: guverteden yuzeye ve kulelere.
	for l in [[Vector3(x0 - 0.6, 0, -6.0), Vector3(x0 - 0.6, g, -6.0)],
			[Vector3(x1 + 0.6, 0, -22.0), Vector3(x1 + 0.6, g, -22.0)],
			[Vector3(-13.0 + 0.9, 0, -32.0), Vector3(-13.0 + 0.9, 14.0, -32.0)],
			[Vector3(23.0 - 0.9, 0, 2.0), Vector3(23.0 - 0.9, 10.0, 2.0)]]:
		_ladder(k, l[0], l[1])
	# Robot kol kaideleri.
	for a in DIG_ARMS:
		k.add(_cyl(1.3, 0.8, 16), "dark", a + Vector3(0, 0.4, 0))


## a'dan b'ye dikey ince merdiven (x yonunde iki ray, basamaklar).
static func _ladder(k: Kit, a: Vector3, b: Vector3) -> void:
	for s in [-0.35, 0.35]:
		k.beam(a + Vector3(0, 0, s), b + Vector3(0, 0, s), 0.06, "steel")
	var n := int(absf(b.y - a.y) / 0.6)
	for i in n + 1:
		var p := a.lerp(b, float(i) / maxf(n, 1))
		k.beam(p + Vector3(0, 0, -0.35), p + Vector3(0, 0, 0.35), 0.05, "steel")


## Kazi araci govdesi (tekerlek ve kepce carki haric). Yerel: ileri -Z,
## orijin tekerlek akslarinin ortasi; rayin uzerinde durur.
static func dig_cart_mesh() -> ArrayMesh:
	var key := "dig:cart"
	if not _meshes.has(key):
		var k := Kit.new(key)
		k.add(_box(Vector3(4.6, 1.6, 6.4)), "orange", Vector3(0, 1.3, 0))
		k.add(_box(Vector3(4.8, 0.3, 6.8)), "dark", Vector3(0, 0.45, 0))
		k.add(_box(Vector3(2.2, 1.6, 2.0)), "hull", Vector3(-1.0, 2.9, 1.6))
		k.add(_box(Vector3(1.9, 0.7, 0.1)), "win", Vector3(-1.0, 3.1, 0.55))
		k.add(_box(Vector3(2.0, 1.0, 2.6)), "steel", Vector3(1.2, 2.6, 1.8))
		# Kepce kolu: carkin yatagina uzanan iki kiris.
		for s in [-1.9, 1.9]:
			k.beam(Vector3(s, 1.6, -2.4), Vector3(s, 1.6, -4.6), 0.35, "steel")
		k.add(_sphere(0.14, 8), "lamp", Vector3(-1.6, 2.2, -3.25))
		k.add(_sphere(0.14, 8), "lamp", Vector3(1.6, 2.2, -3.25))
		k.add(_cyl(0.06, 1.6, 6), "steel", Vector3(1.8, 3.6, 2.6))
		_meshes[key] = k.commit()
	return _meshes[key]


static func dig_wheel_mesh() -> ArrayMesh:
	var key := "dig:wheel"
	if not _meshes.has(key):
		var k := Kit.new(key)
		k.add(_cyl(0.85, 0.6, 14), "dark", Vector3.ZERO, _HX)
		k.add(_cyl(0.45, 0.66, 10), "steel", Vector3.ZERO, _HX)
		for i in 6:
			var a := i * TAU / 6.0
			k.add(_box(Vector3(0.64, 0.12, 0.3)), "steel", Vector3(0, sin(a) * 0.86, cos(a) * 0.86), Vector3(a, 0, 0))
		_meshes[key] = k.commit()
	return _meshes[key]


## Kepce carki: X ekseni etrafinda doner; cevresinde kovalar.
static func dig_bucket_mesh() -> ArrayMesh:
	var key := "dig:bucket"
	if not _meshes.has(key):
		var k := Kit.new(key)
		k.add(_torus(1.9, 0.18), "steel", Vector3.ZERO, Vector3(0, 0, PI / 2))
		k.add(_cyl(0.35, 3.6, 10), "dark", Vector3.ZERO, _HX)
		for i in 8:
			var a := i * TAU / 8.0
			var p := Vector3(0, sin(a) * 2.0, cos(a) * 2.0)
			k.add(_box(Vector3(1.4, 0.7, 0.8)), "orange", p, Vector3(a, 0, 0))
			k.beam(Vector3.ZERO, p * 0.9, 0.12, "steel")
		_meshes[key] = k.commit()
	return _meshes[key]


## Robot kol parcasi: boyu boyunca +Y'ye uzanan kiris, ucunda eklem.
static func dig_arm_mesh(length: float, tool := false) -> ArrayMesh:
	var key := "dig:arm%.1f%d" % [length, int(tool)]
	if not _meshes.has(key):
		var k := Kit.new(key)
		k.add(_box(Vector3(0.6, length, 0.6)), "orange" if not tool else "hull", Vector3(0, length * 0.5, 0))
		k.add(_cyl(0.5, 0.9, 12), "dark", Vector3.ZERO, _HX)
		if tool:
			for s in [-0.35, 0.35]:
				k.add(_box(Vector3(0.15, 0.9, 0.3)), "steel", Vector3(s, length + 0.4, 0))
			k.add(_sphere(0.12, 8), "lamp", Vector3(0, length, 0.35))
		_meshes[key] = k.commit()
	return _meshes[key]


## Robot istasyonunun sarj besikleri (yerel; robotun ayak ucu).
const ROBOT_PADS: Array[Vector3] = [Vector3(-2.7, AXIS - 1.2, -2.7), Vector3(2.7, AXIS - 1.2, -2.7),
	Vector3(2.7, AXIS - 1.2, 2.7), Vector3(-2.7, AXIS - 1.2, 2.7)]


## Tek robot (ayak ucu orijinde, -Z ileri): isci animasyonu icin.
static func mini_robot_mesh() -> ArrayMesh:
	var key := "work:robot"
	if not _meshes.has(key):
		var k := Kit.new(key)
		_mini_robot(k, Vector3.ZERO, PI)
		# Manevra memeleri.
		for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
			k.add(_cyl(0.07, 0.18, 6), "dark", Vector3(0, 0.75, 0) + d * 0.48, Vector3(0, 0, PI / 2) if d.x != 0 else Vector3(PI / 2, 0, 0))
		_meshes[key] = k.commit()
	return _meshes[key]


## Uzay giysili insan (ayak ucu orijinde, -Z ileri): beyaz giysi, altin vizor,
## sirt cantasi.
static func astronaut_mesh() -> ArrayMesh:
	var key := "work:astro"
	if not _meshes.has(key):
		var k := Kit.new(key)
		k.add(_box(Vector3(0.62, 0.72, 0.4)), "fabric", Vector3(0, 1.25, 0))
		k.add(_box(Vector3(0.56, 0.3, 0.36)), "fabric", Vector3(0, 0.82, 0))
		k.add(_sphere(0.27, 14), "fabric", Vector3(0, 1.82, 0))
		k.add(_sphere(0.2, 12), "gold", Vector3(0, 1.84, -0.12))
		k.add(_box(Vector3(0.56, 0.7, 0.28)), "fabric", Vector3(0, 1.3, 0.33))
		k.add(_box(Vector3(0.4, 0.08, 0.05)), "blue", Vector3(0, 1.42, -0.21))
		k.add(_sphere(0.05, 6), "red", Vector3(0.2, 1.55, 0.48))
		for sx in [-1.0, 1.0]:
			k.beam(Vector3(sx * 0.38, 1.52, 0), Vector3(sx * 0.48, 1.18, -0.2), 0.16, "fabric")
			k.beam(Vector3(sx * 0.48, 1.18, -0.2), Vector3(sx * 0.3, 1.1, -0.55), 0.14, "fabric")
			k.add(_sphere(0.09, 8), "dark", Vector3(sx * 0.3, 1.1, -0.6))
			k.beam(Vector3(sx * 0.16, 0.72, 0), Vector3(sx * 0.2, 0.36, 0.06), 0.2, "fabric")
			k.beam(Vector3(sx * 0.2, 0.36, 0.06), Vector3(sx * 0.2, 0.04, 0.0), 0.18, "fabric")
			k.add(_box(Vector3(0.2, 0.1, 0.3)), "dark", Vector3(sx * 0.2, 0.03, -0.06))
		_meshes[key] = k.commit()
	return _meshes[key]
