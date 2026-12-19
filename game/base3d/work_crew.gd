extends Node3D
## Iscilerin animasyonu (yalniz gorsel; is hizini etkilemez).
## Robotlar robot istasyonunun besiklerinde bekler; is verilince kalkar,
## istasyonun yarim modul ustune yukselir, manevra puskurtmeleriyle suzulerek
## isin ustune gelir ve modulun dibine iner. Insanlar uzay giysisiyle yasam
## modulunun tepesinden cikar, ayni yoldan gelir. Kurulumda kimildamadan kaynak
## yapar, sonra kayarak baska bir aciya gecip yine kaynak yaparlar; bakimda
## modulun cevresinde doner, arada durup calisirlar. Is bitince yuvalarina donerler.

const ModuleArt := preload("res://game/base3d/module_art.gd")

const CRUISE_Y := ModuleArt.AXIS + 3.2 + ModuleArt.CELL * 0.5   ## yolculuk yuksekligi
const ROBOT_SPEED := 6.0             ## m/sn
const CREW_SPEED := 3.6
const MAX_BUILD := 3                 ## bir iste en cok bu kadar figur
const MAX_MAINT := 2
const WORK_R := 5.2                  ## modulun merkezinden calisma uzakligi (m)
const BUILD_R := 0.6                 ## kurulumda r'nin bu kadari: modulun dibi
const WELD_HOLD := 3.4               ## kurulumda kimildamadan kaynak (sn)
const SHIFT_TIME := 2.0              ## baska aciya kayma (sn)
const C_WELD := Color(0.75, 0.88, 1.0)

enum { HOME, GO, WORK }

var _robot_homes: Array = []         ## besik konumlari (dunya)
var _crew_homes: Array = []          ## yasam modulu kapaklari (dunya)
var _robots: Array = []              ## ajan sozlukleri
var _crew: Array = []
var _robot_total := 0
var _jobs := { "robot": {}, "crew": {} }
var _clock := 0.0
## Oyun hizina gore animasyon carpani; 0 = durur (oyun duraklatildi).
var time_scale := 1.0
## Dusuk grafik: kaynak isigi ve puskurtme bulutlari cizilmez.
var low := false


## Yuvalar: yerlesim degisince. robots: istasyondaki robot sayisi.
func set_homes(robot_homes: Array, crew_homes: Array, robots: int) -> void:
	_robot_homes = robot_homes
	_crew_homes = crew_homes
	_robot_total = robots
	var want := mini(robots, robot_homes.size())
	while _robots.size() < want:
		_robots.append(_make_agent(true, _robots.size()))
	while _robots.size() > want:
		var a: Dictionary = _robots.pop_back()
		(a["node"] as Node3D).queue_free()
	for i in _robots.size():
		var a: Dictionary = _robots[i]
		a["home"] = robot_homes[i]
		if a["state"] == HOME:
			_place(a, a["home"], 0.0)
	for a in _crew:
		a["home"] = _nearest(crew_homes, a["pos"])


func reset() -> void:
	for a in _robots + _crew:
		(a["node"] as Node3D).queue_free()
	_robots = []
	_crew = []
	_robot_homes = []
	_crew_homes = []
	_robot_total = 0
	_jobs = { "robot": {}, "crew": {} }


## Isler: kind -> { kind: "build"|"maint", center: Vector3, r: float } ya da {}.
## robot ve crew ayri; n: o iste calisan sayisi.
func set_jobs(robot_job: Dictionary, robot_n: int, crew_job: Dictionary, crew_n: int) -> void:
	_jobs["robot"] = robot_job
	_jobs["crew"] = crew_job
	var rn := 0 if robot_job.is_empty() else mini(robot_n, MAX_MAINT if robot_job["kind"] == "maint" else MAX_BUILD)
	var cn := 0 if crew_job.is_empty() or _crew_homes.is_empty() else mini(crew_n, MAX_MAINT if crew_job["kind"] == "maint" else MAX_BUILD)
	while _crew.size() < cn:
		var a := _make_agent(false, _crew.size())
		a["home"] = _crew_homes[_crew.size() % _crew_homes.size()]
		_place(a, a["home"] - Vector3(0, 1.8, 0), 0.0)
		(a["node"] as Node3D).visible = false
		_crew.append(a)
	_assign(_robots, robot_job, rn)
	_assign(_crew, crew_job, cn)


func _assign(agents: Array, job: Dictionary, n: int) -> void:
	for i in agents.size():
		var a: Dictionary = agents[i]
		var key := "" if i >= n else "%s@%s/%d" % [job["kind"], str(job["center"]), n]
		if key == a["job"]:
			continue
		a["job"] = key
		if key == "":
			_go(a, a["home"], null)
		else:
			var spot := _spot(job, i, n, 0.0)
			_go(a, spot, { "job": job, "slot": i, "n": n })


func _make_agent(robot: bool, i: int) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var body := MeshInstance3D.new()
	body.mesh = ModuleArt.mini_robot_mesh() if robot else ModuleArt.astronaut_mesh()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	# Olcekten biraz iri: uzaktan da secilsinler.
	root.scale = Vector3.ONE * (1.6 if robot else 1.5)
	var puffs: Array = []
	for k in 2:
		var p := MeshInstance3D.new()
		p.mesh = ModuleArt._sphere(0.07, 6)
		p.material_override = ModuleArt.mat("puff")
		p.visible = false
		root.add_child(p)
		puffs.append(p)
	var weld := MeshInstance3D.new()
	weld.mesh = ModuleArt._sphere(0.16, 8)
	weld.material_override = ModuleArt.mat("flame")
	weld.visible = false
	root.add_child(weld)
	var light := OmniLight3D.new()
	light.light_color = C_WELD
	light.omni_range = 5.0
	light.light_energy = 0.0
	light.shadow_enabled = false
	weld.add_child(light)
	return { "node": root, "body": body, "puffs": puffs, "puff_t": [0.0, 0.0], "weld": weld, "light": light,
		"robot": robot, "state": HOME, "job": "", "home": Vector3.ZERO, "pos": Vector3.ZERO, "yaw": 0.0,
		"path": [], "seg": 0, "seg_t": 0.0, "work": null, "seed": float(i) * 2.37 + (0.0 if robot else 1.1),
		"tool": Vector3(0, 0.85, -0.6) if robot else Vector3(0, 1.1, -0.75) }


func _place(a: Dictionary, p: Vector3, yaw: float) -> void:
	a["pos"] = p
	a["yaw"] = yaw
	var n: Node3D = a["node"]
	n.position = p
	n.rotation = Vector3(0, yaw, 0)


func _nearest(list: Array, p: Vector3) -> Vector3:
	var best: Vector3 = list[0] if not list.is_empty() else p
	for q: Vector3 in list:
		if q.distance_to(p) < best.distance_to(p):
			best = q
	return best


## Iste i. figurun yeri: modulun cevresinde esit aralikli.
func _spot(job: Dictionary, i: int, n: int, angle: float) -> Vector3:
	var c: Vector3 = job["center"]
	var a := TAU * float(i) / maxf(n, 1) + 0.6 + angle
	var y := ModuleArt.AXIS - 0.6 + float(i % 2) * 1.4
	if job.has("rx"):
		# Kizaktaki gemi: govdenin cevresinde elips, govdeye yakin.
		return c + Vector3(cos(a) * float(job["rx"]), y, sin(a) * float(job["rz"]))
	var r: float = float(job.get("r", WORK_R)) * (BUILD_R if job["kind"] == "build" else 1.0)
	return c + Vector3(cos(a) * r, y, sin(a) * r)


## Yol: once yukari, yolculuk yuksekliginde ustune, sonra in.
func _go(a: Dictionary, to: Vector3, work: Variant) -> void:
	var from: Vector3 = a["pos"]
	var path: Array = [from]
	if from.distance_to(to) > 2.5:
		path.append(Vector3(from.x, maxf(CRUISE_Y, from.y), from.z))
		path.append(Vector3(to.x, maxf(CRUISE_Y, to.y), to.z))
	path.append(to)
	a["path"] = path
	a["seg"] = 0
	a["seg_t"] = 0.0
	a["work"] = work
	a["state"] = GO
	(a["node"] as Node3D).visible = true
	_puff(a, 0)


func _puff(a: Dictionary, k: int) -> void:
	(a["puff_t"] as Array)[k] = 0.45


func _process(delta: float) -> void:
	delta *= maxf(time_scale, 0.0)
	if delta <= 0.0:
		return
	if not is_visible_in_tree():
		return
	_clock += delta
	for a in _robots:
		_step(a, delta)
	for a in _crew:
		_step(a, delta)


func _step(a: Dictionary, delta: float) -> void:
	var node: Node3D = a["node"]
	var welding := false
	match int(a["state"]):
		HOME:
			if a["robot"]:
				_place(a, a["home"], a["yaw"])
		GO:
			var path: Array = a["path"]
			var seg: int = a["seg"]
			var p0: Vector3 = path[seg]
			var p1: Vector3 = path[seg + 1]
			var length := maxf(p0.distance_to(p1), 0.01)
			var speed := ROBOT_SPEED if a["robot"] else CREW_SPEED
			a["seg_t"] = minf(float(a["seg_t"]) + delta * speed / length, 1.0)
			var u := smoothstep(0.0, 1.0, float(a["seg_t"]))
			var p := p0.lerp(p1, u)
			var flat := Vector3(p1.x - p0.x, 0, p1.z - p0.z)
			var yaw: float = a["yaw"]
			if flat.length() > 0.5:
				yaw = lerp_angle(yaw, atan2(-flat.x, -flat.z), clampf(delta * 3.0, 0.0, 1.0))
			_place(a, p, yaw)
			# Frenleme puskurtmesi: segmentin sonuna dogru.
			if float(a["seg_t"]) > 0.8 and float((a["puff_t"] as Array)[1]) <= 0.0 and length > 1.0:
				_puff(a, 1)
			if float(a["seg_t"]) >= 1.0:
				a["seg"] = seg + 1
				a["seg_t"] = 0.0
				(a["puff_t"] as Array)[1] = 0.0
				if int(a["seg"]) >= path.size() - 1:
					if a["work"] == null:
						a["state"] = HOME
						a["yaw"] = yaw
						if not a["robot"]:
							node.visible = false
					else:
						a["state"] = WORK
						a["work_t"] = 0.0
						a["ang"] = 0.0
						a["ang0"] = 0.0
						a["shifting"] = false
				else:
					_puff(a, 0)
		WORK:
			var w: Dictionary = a["work"]
			var job: Dictionary = w["job"]
			a["work_t"] = float(a.get("work_t", 0.0)) + delta
			var t: float = a["work_t"] + float(a["seed"])
			var c: Vector3 = job["center"]
			var p: Vector3
			if job["kind"] == "maint":
				# Modulun cevresinde doner; her 7 sn'nin 2'sinde durup calisir.
				var cyc := fposmod(t, 7.0)
				var moved := floorf(t / 7.0) * 5.0 + minf(cyc, 5.0)
				var base: Vector3 = _spot(job, int(w["slot"]), int(w["n"]), moved * 0.32)
				p = base + Vector3(0, sin(t * 0.9) * 0.25, 0)
				welding = cyc > 5.2 and fposmod(t * 3.0, 1.0) < 0.7
				if cyc > 4.6 and cyc < 4.7 and float((a["puff_t"] as Array)[1]) <= 0.0:
					_puff(a, 1)
			else:
				# Kurulum: dipte kimildamadan kaynak, sonra kayarak baska bir aci.
				var wt: float = a["work_t"]
				var cyc_len := WELD_HOLD + SHIFT_TIME
				var cyc := fposmod(wt, cyc_len)
				if cyc < WELD_HOLD:
					a["shifting"] = false
					a["ang0"] = a["ang"]
					p = _spot(job, int(w["slot"]), int(w["n"]), float(a["ang"]))
					welding = fposmod(t * 9.0, 1.0) < 0.75 and fposmod(t, 1.7) < 1.3
				else:
					if not a["shifting"]:
						# Yeni aci: kucuk adim; tek/cift figurler ters yone kayar.
						a["shifting"] = true
						a["ang0"] = a["ang"]
						a["ang"] = float(a["ang"]) + (0.7 + fposmod(float(a["seed"]) * 3.1 + floorf(wt / cyc_len), 0.6)) \
							* (1.0 if int(w["slot"]) % 2 == 0 else -1.0)
						_puff(a, 0)
					# Aci uzerinden kayar: modulun/govdenin icinden gecmez.
					var u := smoothstep(0.0, 1.0, (cyc - WELD_HOLD) / SHIFT_TIME)
					p = _spot(job, int(w["slot"]), int(w["n"]), lerpf(float(a["ang0"]), float(a["ang"]), u))
			var to_c := Vector3(c.x - p.x, 0, c.z - p.z)
			var yaw := atan2(-to_c.x, -to_c.z)
			_place(a, p, lerp_angle(float(a["yaw"]), yaw, clampf(delta * 4.0, 0.0, 1.0)))
	# Kaynak isiltisi.
	var weld: MeshInstance3D = a["weld"]
	weld.visible = welding
	weld.position = a["tool"]
	var light: OmniLight3D = a["light"]
	light.visible = welding and not low
	if welding:
		var f := 0.6 + 0.4 * sin(_clock * 53.0 + float(a["seed"]) * 7.0)
		weld.scale = Vector3.ONE * (0.6 + f)
		light.light_energy = 1.6 * f
	else:
		light.light_energy = 0.0
	# Manevra puskurtmeleri: kisa beyaz bulut, hareketin tersine.
	var puffs: Array = a["puffs"]
	var pt: Array = a["puff_t"]
	for k in 2:
		var left := float(pt[k])
		var pf: MeshInstance3D = puffs[k]
		pf.visible = left > 0.0 and not low
		if left > 0.0:
			pt[k] = left - delta
			var age := 1.0 - left / 0.45
			var dir := Vector3(0, -1, 0) if k == 0 else Vector3(0, 0, -1)
			pf.position = Vector3(0, 0.75 if a["robot"] else 1.3, 0) + dir * (0.35 + age * 0.6) \
				+ Vector3(0.45 * (1 - k * 2), 0, 0)
			pf.scale = Vector3.ONE * (0.5 + age * 1.0) * (1.0 - age * 0.6)
