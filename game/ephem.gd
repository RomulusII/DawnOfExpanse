class_name Ephem
extends RefCounted
## Gok hesabi (yalniz gosterim): gezegenler, Ay, asteroit adaylari, Safak'in
## yorungesi ve yildizlar. Butun ekranlar (Safak, gemi, harita) yerleri ve
## yonleri BURADAN alir; hicbir ekranin kendi gok modeli yoktur.
##
## Cerceveler (hepsi sag elli):
##   ekliptik  — x ilkbahar noktasi, y ekliptikte 90 derece ileri, z kuzey.
##   sahne     — Godot: x = ekl. x, y = ekl. z (kuzey yukari), z = -ekl. y.
##   yildiz    — stars.png'nin cercevesi (star_sky.gdshaderinc): +y gok kuzeyi.
## Buradaki Vector3'ler SAHNE cercevesindedir; aksi yazilidir.
##
## Titreme: Vector3 32 bit'tir; Gunes merkezli konumda en kucuk adim ~10 km.
## Bu yuzden Dunya'nin cevresindekiler (Ay, Safak) Dunya'ya GORE verilir ve
## her ekran baktigi cismi merkeze alir; buyuk sayilar ekrana cikmadan cikarilir.

const J2000 := 2451545.0
const AU_KM := 149597870.7
const EARTH_KM := 6371.0
const MOON_KM := 1737.4
const SUN_KM := 695700.0
const MOON_DIST_KM := 384400.0
const OBLIQUITY := 0.40909280            ## ekliptik egimi (radyan, 23,44 derece)

## Safak'in yorunge duzleminin Gunes'e egimi. Sabittir: Gunes yil boyu ayni
## yukseklikte kalir, golge suresi degismez (guc ve isi hesabi bunu varsayar).
const BETA := 0.594
const ALT_KM := 420.0                    ## haritadaki Safak halkasinin irtifasi

## Gezegenler: Kepler ogeleri J2000 ve yuzyillik degisim (JPL, Standish,
## "Approximate Positions of the Planets", 1800–2050): a (AU), e, I, L, ϖ, Ω
## (derece). size: haritadaki simge boyu (Dunya = 1); km: gercek yaricap.
const PLANETS := [
	{ "id": "mercury", "name": "Merkür", "color": Color(0.64, 0.6, 0.56), "size": 0.45, "km": 2440.0,
		"el": [0.38709927, 0.20563593, 7.00497902, 252.25032350, 77.45779628, 48.33076593],
		"rate": [0.00000037, 0.00001906, -0.00594749, 149472.67411175, 0.16047689, -0.12534081] },
	{ "id": "venus", "name": "Venüs", "color": Color(0.93, 0.84, 0.6), "size": 0.9, "km": 6052.0,
		"el": [0.72333566, 0.00677672, 3.39467605, 181.97909950, 131.60246718, 76.67984255],
		"rate": [0.00000390, -0.00004107, -0.00078890, 58517.81538729, 0.00268329, -0.27769418] },
	{ "id": "earth", "name": "Dünya", "color": Color(0.25, 0.5, 0.92), "size": 1.0, "km": 6371.0,
		"el": [1.00000261, 0.01671123, -0.00001531, 100.46457166, 102.93768193, 0.0],
		"rate": [0.00000562, -0.00004392, -0.01294668, 35999.37244981, 0.32327364, 0.0] },
	{ "id": "mars", "name": "Mars", "color": Color(0.82, 0.42, 0.27), "size": 0.6, "km": 3390.0,
		"el": [1.52371034, 0.09339410, 1.84969142, -4.55343205, -23.94362959, 49.55953891],
		"rate": [0.00001847, 0.00007882, -0.00813131, 19140.30268499, 0.44441088, -0.29257343] },
	{ "id": "jupiter", "name": "Jüpiter", "color": Color(0.86, 0.73, 0.56), "size": 2.4, "km": 69911.0,
		"el": [5.20288700, 0.04838624, 1.30439695, 34.39644051, 14.72847983, 100.47390909],
		"rate": [-0.00011607, -0.00013253, -0.00183714, 3034.74612775, 0.21252668, 0.20469106] },
	{ "id": "saturn", "name": "Satürn", "color": Color(0.9, 0.82, 0.6), "size": 2.1, "km": 58232.0,
		"el": [9.53667594, 0.05386179, 2.48599187, 49.95424423, 92.59887831, 113.66242448],
		"rate": [-0.00125060, -0.00050991, 0.00193609, 1222.49362201, -0.41897216, -0.28867794] },
	{ "id": "uranus", "name": "Uranüs", "color": Color(0.62, 0.86, 0.9), "size": 1.5, "km": 25362.0,
		"el": [19.18916464, 0.04725744, 0.77263783, 313.23810451, 170.95427630, 74.01692503],
		"rate": [-0.00196176, -0.00004397, -0.00242939, 428.48202785, 0.40805281, 0.04240589] },
	{ "id": "neptune", "name": "Neptün", "color": Color(0.36, 0.52, 0.96), "size": 1.45, "km": 24622.0,
		"el": [30.06992276, 0.00859048, 1.77004347, -55.12002969, 44.96476227, 131.78422574],
		"rate": [0.00026291, 0.00005105, 0.00035372, 218.45945325, -0.32241464, -0.00508664] },
]
const EARTH := 2


# ------------------------------------------------------------------ tarih ---

## "YYYY-AA-GG" -> Julyen gunu (gece yarisi).
static func jd_of(date: String) -> float:
	var p := date.split("-")
	if p.size() != 3:
		return J2000
	var y := int(p[0])
	var m := int(p[1])
	var d := int(p[2])
	if m <= 2:
		y -= 1
		m += 12
	var a := y / 100
	var b := 2 - a + a / 4
	return floorf(365.25 * (y + 4716)) + floorf(30.6001 * (m + 1)) + d + b - 1524.5


## Bilgisayarin saatine gore bugunun Julyen gunu.
static func real_jd() -> float:
	return Time.get_unix_time_from_system() / 86400.0 + 2440587.5


# --------------------------------------------------------------- gezegenler ---

## Ekliptik (x, y, z) -> sahne.
static func to_scene(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, z, -y)


## Yorunge ogeleri o gun icin: [a, e, egim, ω, Ω, ortalama anomali] (radyan).
static func elements(i: int, jd: float) -> Array:
	var el: Array = PLANETS[i]["el"]
	var rt: Array = PLANETS[i]["rate"]
	var t := (jd - J2000) / 36525.0
	var node: float = el[5] + rt[5] * t
	var peri: float = el[4] + rt[4] * t
	var lon: float = el[3] + rt[3] * t
	return [el[0] + rt[0] * t, el[1] + rt[1] * t, deg_to_rad(el[2] + rt[2] * t),
		deg_to_rad(peri - node), deg_to_rad(node), deg_to_rad(fposmod(lon - peri + 180.0, 360.0) - 180.0)]


## Yorungede eksantrik anomalisi ecc olan nokta (AU).
static func orbit_point(o: Array, ecc: float) -> Vector3:
	var a: float = o[0]
	var e: float = o[1]
	var inc: float = o[2]
	var w: float = o[3]
	var node: float = o[4]
	var xp := a * (cos(ecc) - e)
	var yp := a * sqrt(1.0 - e * e) * sin(ecc)
	return to_scene(
		(cos(w) * cos(node) - sin(w) * sin(node) * cos(inc)) * xp + (-sin(w) * cos(node) - cos(w) * sin(node) * cos(inc)) * yp,
		(cos(w) * sin(node) + sin(w) * cos(node) * cos(inc)) * xp + (-sin(w) * sin(node) + cos(w) * cos(node) * cos(inc)) * yp,
		sin(w) * sin(inc) * xp + cos(w) * sin(inc) * yp)


## Gezegenin Gunes'e gore yeri (AU).
static func planet(i: int, jd: float) -> Vector3:
	var o := elements(i, jd)
	var e: float = o[1]
	var mean: float = o[5]
	var ecc := mean + e * sin(mean)
	for _k in 6:
		ecc -= (ecc - e * sin(ecc) - mean) / (1.0 - e * cos(ecc))
	return orbit_point(o, ecc)


## Asteroit adayinin yeri (AU; yalniz gosterim). Aday kusaktadir ve kusagin
## noktalari gibi kendi Kepler hiziyla doner (belt.gdshader ile ayni baginti:
## 2,2 AU'da tur 3,3 yil, 3,2 AU'da 5,7 yil). Kalkis penceresi oyun kuralidir
## (gunler), haritadaki yerle bagli degildir: pencere yazi ve hat rengiyle
## gorunur. index adayin degismeyen sirasidir (yeni aday bulununca eskiler yer
## degistirmesin): her aday bir yorunge disarida, baslangic acisi altin aciyla
## dagilir (komsu adaylar ust uste binmez).
const NEA_INNER_AU := 2.2
const NEA_STEP_AU := 0.12
const NEA_SPREAD := 2.39996323            ## altin aci (radyan)
const KEPLER_RAD_PER_DAY := 0.01720210    ## 1 AU'da gunluk aci (Gauss sabiti)

static func nea(jd: float, index: int) -> Vector3:
	var a := NEA_INNER_AU + NEA_STEP_AU * index
	var ang := NEA_SPREAD * index + (jd - J2000) * KEPLER_RAD_PER_DAY / (a * sqrt(a))
	return to_scene(cos(ang) * a, sin(ang) * a, 0.0)


# ------------------------------------------------------------- Dunya ve Ay ---

## Gunes'in Dunya'dan ekliptik boylami (radyan).
static func sun_lon(jd: float) -> float:
	var ep := planet(EARTH, jd)
	return atan2(ep.z, -ep.x)


## Ay'in ekliptik boylami (radyan, kaba formul).
static func moon_lon(jd: float) -> float:
	var d := jd - J2000
	return deg_to_rad(fposmod(218.316 + 13.176396 * d + 6.289 * sin(deg_to_rad(134.963 + 13.064993 * d)), 360.0))


## Ay'in Dunya'ya gore yeri (km): uzaklik ve 5 derecelik egim dahil.
static func moon_km(jd: float) -> Vector3:
	return moon_km_at(moon_lon(jd), jd)


static func moon_km_at(lon: float, jd: float) -> Vector3:
	return moon_km_of(lon, moon_anom(jd), moon_node(jd))


const MOON_A_KM := 385001.0
const MOON_ECC := 20905.0 / 385001.0
const MOON_INCL := 0.0895005          ## 5,128 derece

## Ay'in ortalama anomalisi (yerberiden aci) ve cikis dugumunun boylami.
static func moon_anom(jd: float) -> float:
	return deg_to_rad(fposmod(134.963 + 13.064993 * (jd - J2000), 360.0))


static func moon_node(jd: float) -> float:
	return deg_to_rad(fposmod(125.044 - 0.052954 * (jd - J2000), 360.0))


## Yer, yorunge ogelerinden: enlem gercek boylamin dugume uzakligindan (Ay
## hep dugumun belirledigi duzlemde kalir), uzaklik anomaliden.
static func moon_km_of(lon: float, anom: float, node: float) -> Vector3:
	var lat := MOON_INCL * sin(lon - node)
	var r := MOON_A_KM * (1.0 - MOON_ECC * cos(anom))
	return to_scene(cos(lon) * cos(lat), sin(lon) * cos(lat), sin(lat)) * r


## Yorunge duzleminin dikmesi (sahnede; Ay'in donus yonu icin sag el).
static func moon_normal(node: float) -> Vector3:
	return Vector3.UP.rotated(to_scene(cos(node), sin(node), 0.0), MOON_INCL)


## Gercek anomali (yerberiden, yorunge duzleminde), ortalama anomaliden.
static func moon_true_anom(anom: float) -> float:
	return anom + 2.0 * MOON_ECC * sin(anom) + 1.25 * MOON_ECC * MOON_ECC * sin(2.0 * anom)


## Dunya'nin donusu: +y kuzey kutbu, +z baslangic boylami (Greenwich).
static func earth_basis(jd: float) -> Basis:
	return earth_basis_at(gmst(jd))


## Greenwich yildiz zamani (radyan).
static func gmst(jd: float) -> float:
	return deg_to_rad(fposmod(280.46062 + 360.98564737 * (jd - J2000), 360.0))


static func earth_basis_at(turn: float) -> Basis:
	var pole := to_scene(0.0, -sin(OBLIQUITY), cos(OBLIQUITY))
	var vernal := Vector3.RIGHT
	var g := vernal.rotated(pole, turn)
	return Basis(pole.cross(g), pole, g)


## Ay'in Dunya'dan gorunen evresi. elong: Ay ile Gunes arasindaki ekliptik
## boylam farki (derece, 0 = yeni ay, 180 = dolunay).
static func moon_phase(jd: float) -> Dictionary:
	return phase_of(moon_lon(jd) - sun_lon(jd))


## Evre, Ay ile Gunes'in boylam farkindan (radyan).
static func phase_of(elong: float) -> Dictionary:
	var e := fposmod(rad_to_deg(elong), 360.0)
	var name := "Yeni Ay"
	for b in [[6.0, "Yeni Ay"], [84.0, "Büyüyen hilal"], [96.0, "İlk dördün"], [174.0, "Büyüyen şişkin Ay"],
			[186.0, "Dolunay"], [264.0, "Küçülen şişkin Ay"], [276.0, "Son dördün"], [354.0, "Küçülen hilal"]]:
		if e < float(b[0]):
			name = String(b[1])
			break
	const DEG_PER_DAY := 360.0 / 29.530589
	return { "elong": e, "illum": (1.0 - cos(deg_to_rad(e))) * 0.5, "name": name,
		"to_full": fposmod(180.0 - e, 360.0) / DEG_PER_DAY, "to_new": fposmod(360.0 - e, 360.0) / DEG_PER_DAY }


# --------------------------------------------------------- Safak'in gokyuzu ---

## Safak'in yorungedeki acisi (0 = Gunes'e en yakin nokta): 90 tick'in gunesli
## 55'i ortalanir.
static func orbit_angle(tick: float) -> float:
	var half := PI * float(Fixed.ORBIT_SUNLIT_TICKS) / float(Fixed.ORBIT_TICKS)
	return -half + fposmod(tick, float(Fixed.ORBIT_TICKS)) / float(Fixed.ORBIT_TICKS) * TAU


## Safak'in sahnesinin eksenleri (dogu, yukari, guney) harita sahnesinde:
## yorunge acisi a, Gunes'in Dunya'dan yonu sun. Yorunge normali, ekliptik
## kuzeyinin Gunes'ten BETA kadar geri yatirilmisidir (Gunes egimi sabit).
static func station_basis(a: float, sun: Vector3) -> Basis:
	var north := Vector3.UP * cos(BETA) - sun * sin(BETA)
	var p := (sun + north * sin(BETA)) / cos(BETA)
	var q := north.cross(p)
	return Basis(q * cos(a) - p * sin(a), p * cos(a) + q * sin(a), -north).orthonormalized()


## Gunes'in Dunya'dan yonu (birim; ekliptik duzlemde).
static func sun_dir(jd: float) -> Vector3:
	var l := sun_lon(jd)
	return to_scene(cos(l), sin(l), 0.0)


## Sahne -> yildiz haritasi. Harita ICRS'tir, saga aciklik sola artar.
static func star_basis() -> Basis:
	var c := cos(OBLIQUITY)
	var s := sin(OBLIQUITY)
	# Ekvatoral (X ilkbahar, Y, Z kuzey): harita yonu (-Y, Z, -X).
	# sahne x = ekl. x; sahne y = ekl. z = (0, -s, c); sahne z = -ekl. y = (0, -c, -s).
	return Basis(Vector3(0.0, 0.0, -1.0), Vector3(s, c, 0.0), Vector3(c, -s, 0.0))
