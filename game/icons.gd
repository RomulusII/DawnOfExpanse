extends RefCounted
## Arayuz simgeleri: 24x24 SVG cizimleri, calisma aninda dokuya cevrilir
## (ice aktarma gerekmez, web'de de calisir). Beyaz cizilir; renk
## dugmenin temasindan (icon_*_color) gelir.

const HEAD := "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' width='24' height='24' fill='none' stroke='#fff' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'>"

const SHAPES := {
	# Alt cubuk
	"menu": "<path d='M4 6.5h16M4 12h16M4 17.5h16'/>",
	"design": "<path d='M4.5 19.5l1.2-4.6L15.6 5a2 2 0 0 1 2.8 0l.6.6a2 2 0 0 1 0 2.8L9.1 18.3z'/><path d='M13.8 6.8l3.4 3.4'/><path d='M13 20.5h7'/>",
	"map": "<path d='M3 6.5l6-2.5 6 2.5 6-2.5v13.5l-6 2.5-6-2.5-6 2.5z'/><path d='M9 4v13.5M15 6.5V20'/>",
	"science": "<path d='M9 3h6M10 3v6.2L4.6 18.6A1.6 1.6 0 0 0 6 21h12a1.6 1.6 0 0 0 1.4-2.4L14 9.2V3'/><path d='M7 15h10'/>",
	"logistics": "<path d='M3 7.5l9-4.5 9 4.5v9l-9 4.5-9-4.5z'/><path d='M3 7.5l9 4.5 9-4.5M12 12v9M7.5 5.2l9 4.6'/>",
	# Bilgi kutusu ac/kapa
	"fold": "<rect x='3' y='3' width='18' height='18' rx='4'/><path d='M8 12h8'/>",
	"unfold": "<rect x='3' y='3' width='18' height='18' rx='4'/><path d='M8 12h8M12 8v8'/>",
	# Istasyonlar
	"base": "<rect x='9.5' y='6' width='5' height='12' rx='1.5'/><path d='M12 6V3M12 18v3M9.5 12H7M14.5 12H17'/><rect x='1.5' y='8' width='5.5' height='8' rx='0.5'/><rect x='17' y='8' width='5.5' height='8' rx='0.5'/><path d='M4.25 8v8M19.75 8v8'/>",
	"outpost": "<path d='M4 14.5l2.5-5.5 5-2.5 5.5 2 3 5.5-3.5 5H8z'/><circle cx='10.5' cy='15' r='2'/><path d='M14.5 10.5l1.5 1'/><path d='M11.5 6.5V2l4 1.6-4 1.6'/>",
	# Gemiler
	"core_ship": "<path d='M2 8h9v8H2z'/><path d='M11 9l9 3-9 3'/><path d='M14 10v4M17 11v2M5 8V5.5M8 8V5.5M5 16v2.5M8 16v2.5'/>",
	"tanker": "<circle cx='7.5' cy='12' r='4.5'/><circle cx='16.5' cy='12' r='4.5'/><path d='M1.5 12H3M21 12h1.5'/>",
	"work_ship": "<path d='M2 11h9v7H2z'/><path d='M11 13l4.5-6 4 3.5'/><path d='M19.5 10.5l2 1.5M19.5 10.5l-.5 2.5'/><circle cx='15.5' cy='7' r='1'/>",
	"research_ship": "<path d='M2 11.5h10v6H2z'/><path d='M12 14.5h2.5'/><path d='M15 8.5a6.5 6.5 0 0 0 5.5 11'/><path d='M17.8 14.2l3.7-3.7'/><circle cx='21.5' cy='10.5' r='0.6'/>",
	"ship": "<path d='M3 9h11l6 3-6 3H3z'/><path d='M6 9v6'/>",
}

static var _cache: Dictionary = {}


## Simgenin dokusu, px kenar uzunlugunda (keskinlik icin buyuk cizip
## dugmede icon_max_width ile kucultmek iyidir).
static func tex(name: String, px: int = 96) -> Texture2D:
	var key := "%s@%d" % [name, px]
	if _cache.has(key):
		return _cache[key]
	var shape: String = SHAPES.get(name, SHAPES["ship"])
	var img := Image.new()
	var err := img.load_svg_from_string(HEAD + shape + "</svg>", px / 24.0)
	var t: Texture2D = null
	if err == OK:
		t = ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


## Gemi turunun simge adi (bilinmeyen tur genel gemi).
static func ship(def_id: String) -> String:
	return def_id if SHAPES.has(def_id) else "ship"
