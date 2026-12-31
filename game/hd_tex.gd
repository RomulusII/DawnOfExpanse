class_name HdTex
extends Node
## Yuksek cozunurluklu uzay dokulari (Dunya seridi 16K, gok ve bulut 8K, harita kuresi 4K): oyun paketine girmez,
## guclu cihaz acilistan sonra sunucudan indirir ve hazir olan dokuyu yerine
## koyar (loaded). Telefon, dusuk grafik ya da destegi olmayan ekran karti
## hic indirmez; indirme yarida kalirsa oyun paketteki dokularla surer.
##
## Dosyalar tools/make_space_tex.gd "hd" ile uretilir: ekran kartinin
## sikistirilmis bicimi (BC1 / BC7), zstd ile paketli. Web'de tarayicinin
## onbellegi, masaustunde user://hd/ yeniden indirmeyi onler. Tarayici buyuk
## dosyayi onbellege almaz (gok 47 MB; denenen tarayicida 8 MB bile alinmadi, 4,5 MB alindi):
## dosyalar PART boyunda parcalara bolunur (ad-vS-0.bin, ad-vS-1.bin, ...).
##
## Her dokunun kendi surumu vardir (VERSIONS) ve adresine girer: doku yeniden
## uretilince surumu artar, adres degisir, onbellekteki eskisi kullanilmaz ve
## yalniz o doku yeniden iner. Sunucu dosyalari bir yil onbellekte tutturur.

signal loaded(name: String, tex: Texture2D)
signal finished(ok: bool)

const EXT := ".bin"                 ## IIS bilinmeyen uzantiyi sunmaz
const MAGIC := 0x44485844           ## "DXHD"
const VERSION := 4                  ## dosya bicimi (baslik)
## Dokularin icerik surumu: tools/make_space_tex.gd ayni sayiyla uretir.
const VERSIONS := { "earth_globe": 1, "earth_day": 1, "earth_clouds": 1, "stars": 2 }
const HEAD := 32
const PART := 4 << 20               ## parca boyu (bayt)
const NAMES := ["earth_globe", "earth_day", "earth_clouds", "stars"]
const MAX_SIDE := 16384             ## en genis doku (Dunya seridi)
const FORMATS := [Image.FORMAT_DXT1, Image.FORMAT_DXT5, Image.FORMAT_RGTC_R, Image.FORMAT_BPTC_RGBA]

var _base := ""
var _queue: Array = []
var _name := ""
var _buf := PackedByteArray()       ## inen parcalar
var _part := 0
var _http: HTTPRequest


## Baslik + zstd ile sikistirilmis doku verisi.
static func pack(img: Image) -> PackedByteArray:
	var raw := img.get_data()
	var out := PackedByteArray()
	out.resize(HEAD)
	out.encode_u32(0, MAGIC)
	out.encode_u32(4, VERSION)
	out.encode_u32(8, img.get_width())
	out.encode_u32(12, img.get_height())
	out.encode_u32(16, img.get_format())
	out.encode_u32(20, 1 if img.has_mipmaps() else 0)
	out.encode_u32(24, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	out.encode_u32(28, out.size())
	return out


## Paketi parcalara boler (uretici) / parca sayisi (ilk parcanin basligindan).
static func split(bytes: PackedByteArray) -> Array:
	var out: Array = []
	for at in range(0, bytes.size(), PART):
		out.append(bytes.slice(at, mini(at + PART, bytes.size())))
	return out


static func part_count(first: PackedByteArray) -> int:
	if first.size() < HEAD or first.decode_u32(0) != MAGIC or first.decode_u32(4) != VERSION:
		return 0
	return ceili(float(first.decode_u32(28)) / PART)


## Bozuk ya da taninmayan dosyada null.
static func unpack(bytes: PackedByteArray) -> Image:
	if bytes.size() <= HEAD or bytes.decode_u32(0) != MAGIC or bytes.decode_u32(4) != VERSION \
			or bytes.decode_u32(28) != bytes.size():
		return null
	var w := bytes.decode_u32(8)
	var h := bytes.decode_u32(12)
	var format := bytes.decode_u32(16)
	var size := bytes.decode_u32(24)
	if w < 4 or h < 4 or w > MAX_SIDE or h > MAX_SIDE or not FORMATS.has(format):
		return null
	var raw := bytes.slice(HEAD).decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		return null
	var img := Image.create_from_data(w, h, bytes.decode_u32(20) == 1, format, raw)
	return null if img == null or img.is_empty() else img


## Bu cihaz dokulari tasir mi: masaustu, BC1 ve BC7 destegi, 16384'luk doku.
static func device_ok(low_gfx: bool) -> bool:
	if low_gfx or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return false
	if not (OS.has_feature("s3tc") and OS.has_feature("bptc")):
		return false
	if OS.has_feature("web"):
		var side: Variant = JavaScriptBridge.eval("(function(){try{var g=document.createElement('canvas').getContext('webgl2');"
			+ "return g?g.getParameter(g.MAX_TEXTURE_SIZE):0}catch(e){return 0}})()", true)
		# deviceMemory yalniz Chromium'da; 8 en buyuk deger. Yoksa engel sayilmaz.
		var mem: Variant = JavaScriptBridge.eval("navigator.deviceMemory||8", true)
		return int(side) >= MAX_SIDE and float(mem) >= 8.0
	return true


## base: "https://.../" ya da (deneme icin) yerel klasor.
func start(base: String) -> void:
	_base = base.trim_suffix("/") + "/"
	_queue = NAMES.duplicate()
	_http = HTTPRequest.new()
	_http.download_chunk_size = 1 << 20
	add_child(_http)
	_http.request_completed.connect(_on_fetched)
	_next()


## Dosya adi: parca -1 ise butun (masaustu onbellegi).
static func file_name(name: String, part := -1) -> String:
	var stem := "%s-v%d" % [name, int(VERSIONS[name])]
	return stem + EXT if part < 0 else "%s-%d%s" % [stem, part, EXT]


func _cache_path() -> String:
	return "user://hd/" + file_name(_name)


func _next() -> void:
	if _queue.is_empty():
		finished.emit(true)
		return
	_name = _queue.pop_front()
	_buf = PackedByteArray()
	_part = 0
	if not OS.has_feature("web") and FileAccess.file_exists(_cache_path()):
		_open(FileAccess.get_file_as_bytes(_cache_path()), false)
	else:
		_fetch()


func _fetch() -> void:
	var file := file_name(_name, _part)
	if not _base.begins_with("http"):
		_add(FileAccess.get_file_as_bytes(_base + file))
	elif _http.request(_base + file) != OK:
		finished.emit(false)


func _on_fetched(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		finished.emit(false)
		return
	_add(body)


func _add(bytes: PackedByteArray) -> void:
	_buf.append_array(bytes)
	_part += 1
	var n := part_count(_buf)
	if n == 0 or bytes.is_empty():
		finished.emit(false)
	elif _part < n:
		_fetch.call_deferred()
	else:
		_open(_buf, _base.begins_with("http"))
		_buf = PackedByteArray()


func _open(bytes: PackedByteArray, save: bool) -> void:
	var img := unpack(bytes)
	if img == null:
		finished.emit(false)
		return
	if save and not OS.has_feature("web"):
		DirAccess.make_dir_recursive_absolute("user://hd")
		# Bu dokunun eski surumleri yer tutmasin.
		for old in DirAccess.get_files_at("user://hd"):
			if old.begins_with(_name + "-v"):
				DirAccess.remove_absolute("user://hd/" + old)
		var f := FileAccess.open(_cache_path(), FileAccess.WRITE)
		if f != null:
			f.store_buffer(bytes)
			f.close()
	loaded.emit(_name, ImageTexture.create_from_image(img))
	# Siradaki doku baska karede: yukleme tek karede ust uste binmesin.
	_next.call_deferred()
