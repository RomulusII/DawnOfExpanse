extends SceneTree
## Uzay dokularini ham kaynaklardan uretir (docs/uzay-kaynaklari.md).
##
##   godot --headless --path . --script res://tools/make_space_tex.gd
##
## Kaynaklar art_src/space/ altindadir (git'e girmez). Cikti
## game/base3d/space/*.png; ice aktarma ayarlari (VRAM sikistirma) yanlarindaki
## .import dosyalarindadir.
##
## Dunya dokulari yalniz ENLEM SERIDIDIR: us ekvator yorungesinde, 400 km'den
## ufuk ~20 derece otede; +-BAND_DEG disi hic gorunmez. Seritte 4K ile ayni
## keskinlik, bellegin ucte biri. Yildizlarda Dunya'nin kapattigi alt kisim atilir.
##
## Yuksek cozunurluklu takim (game/hd_tex.gd: guclu cihaz sunucudan indirir):
##
##   godot --headless --path . --script res://tools/make_space_tex.gd -- hd <kaynak klasoru> <cikti klasoru>
##
## Git'e ve oyun paketine girmez (16K gok tek basina ~100 MB). Dosyalar ekran
## kartinin sikistirilmis bicimindedir (ice aktarma hattinin yaptigi is burada
## elle yapilir), zstd ile paketlenir; bicim HdTex.pack / HdTex.unpack.

var SRC := "res://art_src/space/"
const OUT := "res://game/base3d/space/"
const BAND_DEG := 33.75             ## Dunya seridi: -BAND..+BAND enlem
const STAR_LOW_DEG := -22.5         ## yildiz haritasinin alt siniri (enlem)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 3 and args[0] == "hd":
		SRC = args[1].replace("\\", "/").trim_suffix("/") + "/"
		_hd(args[2].replace("\\", "/").trim_suffix("/") + "/")
		quit()
		return
	if OS.get_cmdline_user_args().has("kure"):
		_globe("earth_globe.png", 2048, 1024)
		quit()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_band("world.topo.bathy.200407.3x5400x2700.jpg", "earth_day.png", 4096, 768, false)
	_band("8k_earth_clouds.jpg", "earth_clouds.png", 4096, 768, true)
	_band("BlackMarble_2016_3km_gray.jpg", "earth_night.png", 2048, 384, true)
	_stars("starmap_2020_4k.exr", "stars.png", 4096, 1280)
	_globe("earth_globe.png", 2048, 1024)
	quit()


func _load(name: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC + name))
	if img != null and img.is_compressed():
		img.decompress()
	if img == null or img.is_empty():
		push_error("kaynak okunamadi: " + name)
		quit(1)
	return img


## Esdikdortgen haritadan +-BAND_DEG seridini kesip w x h'ye indirir.
func _band(src: String, out: String, w: int, h: int, gray: bool) -> void:
	_band_img(src, w, h, gray).save_png(ProjectSettings.globalize_path(OUT + out))
	print("%s -> %s %dx%d" % [src, out, w, h])


func _band_img(src: String, w: int, h: int, gray: bool) -> Image:
	var img := _load(src)
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var H := img.get_height()
	var y0 := roundi((90.0 - BAND_DEG) / 180.0 * H)
	var y1 := roundi((90.0 + BAND_DEG) / 180.0 * H)
	var cut := img.get_region(Rect2i(0, y0, img.get_width(), y1 - y0))
	cut.resize(w, h, Image.INTERPOLATE_LANCZOS)
	if gray:
		cut.convert(Image.FORMAT_L8)
	return cut


## Haritadaki Dunya kuresi: butun enlemler, bulutlar ustune islenmis (tek doku).
func _globe(out: String, w: int, h: int) -> void:
	_globe_img(w, h).save_png(ProjectSettings.globalize_path(OUT + out))
	print("%s %dx%d" % [out, w, h])


func _globe_img(w: int, h: int) -> Image:
	var day := _load("world.topo.bathy.200407.3x5400x2700.jpg")
	var cloud := _load("8k_earth_clouds.jpg")
	for img: Image in [day, cloud]:
		img.convert(Image.FORMAT_RGB8)
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	for y in h:
		for x in w:
			var c := day.get_pixel(x, y)
			var k := smoothstep(0.12, 0.8, cloud.get_pixel(x, y).r) * 0.85
			day.set_pixel(x, y, c.lightened(0.06).lerp(Color(0.95, 0.96, 0.98), k))
	return day


## HDR yildiz haritasi: +90..STAR_LOW_DEG enlemini keser, ton eslemeyle
## sRGB'ye cevirir. Parlaklik tavani yildizlarin sonuk ama secik kalmasi icin.
func _stars(src: String, out: String, w: int, h: int) -> void:
	_stars_img(src, w, h).save_png(ProjectSettings.globalize_path(OUT + out))


func _stars_img(src: String, w: int, h: int) -> Image:
	var img := _load(src)
	var H := img.get_height()
	var y1 := roundi((90.0 - STAR_LOW_DEG) / 180.0 * H)
	var cut := img.get_region(Rect2i(0, 0, img.get_width(), y1))
	img = null
	cut.convert(Image.FORMAT_RGBF)
	if cut.get_width() != w or cut.get_height() != h:
		cut.resize(w, h, Image.INTERPOLATE_CUBIC)
	# Ortalama parlakliga gore pozlama: gok zemini koyu, yildizlar secik.
	var sum := 0.0
	var n := 0
	for y in range(0, h, 8):
		for x in range(0, w, 8):
			var c := cut.get_pixel(x, y)
			sum += (c.r + c.g + c.b) / 3.0
			n += 1
	var mean := sum / maxf(n, 1)
	var expo := 0.02 / maxf(mean, 1e-6)
	const BLACK := 0.012               ## bu altindaki gok zemini siyaha iner
	var ldr := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var c := cut.get_pixel(x, y) * expo
			# Reinhard + gamma: parlak yildizlar patlamadan sigsin.
			var m := Color(c.r / (1.0 + c.r), c.g / (1.0 + c.g), c.b / (1.0 + c.b))
			m = Color(maxf(m.r - BLACK, 0.0), maxf(m.g - BLACK, 0.0), maxf(m.b - BLACK, 0.0)) / (1.0 - BLACK)
			ldr.set_pixel(x, y, Color(pow(m.r, 1.0 / 2.2), pow(m.g, 1.0 / 2.2), pow(m.b, 1.0 / 2.2)))
	print("%s -> %dx%d (ortalama %.5f, pozlama %.1f)" % [src, w, h, mean, expo])
	return ldr


## Yuksek cozunurluklu takim: gok 8K (starmap_2020_16k.exr'den; 16K denendi,
## ayrinti gereginden fazlaydi), Dunya'nin gunduz
## seridi 16K (earth_day_band_16k.png: tools/make_earth_band.ps1 uretir, cunku
## Godot 21600 piksellik kaynagi acamaz), bulut 8K, harita kuresi 4K.
func _hd(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	_hd_write(out_dir, "earth_globe", _globe_img(4096, 2048), true, false)
	var day := _load("earth_day_band_16k.png")
	day.convert(Image.FORMAT_RGB8)
	_hd_write(out_dir, "earth_day", day, true, true)
	day = null
	_hd_write(out_dir, "earth_clouds", _band_img("8k_earth_clouds.jpg", 8192, 1536, false), true, true)
	_hd_write(out_dir, "stars", _stars_img("starmap_2020_16k.exr", 8192, 2560), false, true)


## fine: BC7, degilse BC1. BC1'in 5-6-5 renk basamaklari koyu gokte, 4x4 bloklari
## yakindan bakilan Dunya yuzeyinde ve bulut kenarlarinda gorunur.
func _hd_write(out_dir: String, name: String, img: Image, mipmaps: bool, fine: bool) -> void:
	var t0 := Time.get_ticks_msec()
	if mipmaps:
		img.generate_mipmaps()
	var err := img.compress(Image.COMPRESS_BPTC if fine else Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
	if err != OK or not img.is_compressed():
		push_error("sikistirilamadi: %s (%d)" % [name, err])
		quit(1)
		return
	var bytes := HdTex.pack(img)
	var parts := HdTex.split(bytes)
	for i in parts.size():
		var f := FileAccess.open(out_dir + HdTex.file_name(name, i), FileAccess.WRITE)
		f.store_buffer(parts[i])
		f.close()
	print("%s-0..%d%s %dx%d bicim %d, %.1f MB (acik %.1f MB), %d sn" % [name, parts.size() - 1, HdTex.EXT, img.get_width(), img.get_height(),
		img.get_format(), bytes.size() / 1048576.0, img.get_data().size() / 1048576.0, (Time.get_ticks_msec() - t0) / 1000])
