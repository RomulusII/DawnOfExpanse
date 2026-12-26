class_name SaveGame
extends RefCounted
## [4] Oyun kaydi: eylem listesi (replay) + kayit anindaki durum.
##
## Iki parca farkli is gorur (docs/05-yol-haritasi §3):
## - Eylem listesi kosunun GERCEK kaydidir; skor ondan dogrulanir.
## - Durum yalnizca hizli yukleme icindir. Uzun bir kampanyayi tick 0'dan
##   yeniden kosturmak dakikalar surer; durumdan yuklemek aninda olur.
## Ikisi ayni kosuyu anlatmak zorundadir: tests/test_save.gd eylem listesini
## bastan kosturup durumla ayni parmak izini verdigini dogrular.
##
## Dosya IO burada, core/ disinda durur (docs/02 §2). Kayitlar user://saves/
## altindadir; masaustunde bu %APPDATA%\Dawn of Expanse\saves\ demektir.

## Dosya biciminin surumu. Ust duzey yapi degisirse artar.
const FORMAT := 1
const DIR := "user://saves/"
const MANUAL_NAME := "manuel"
const AUTO_PREFIX := "oto-"
const AUTO_SLOTS := 3


## Yukleme sonucu. error bossa sim ve replay hazirdir.
class Loaded extends RefCounted:
	var sim: Sim
	var replay: Replay
	var tick: int = 0
	var error: String = ""
	## Kayit baska bir icerikle (data/*.json) yazilmis. Durum yine yuklenir ama
	## eylem listesi artik bu kosuyu uretmez: skor dogrulanamaz.
	var content_changed := false


static func manual_path() -> String:
	return DIR + MANUAL_NAME + ".json"


## Siradaki otomatik kayit yeri: bos olan, yoksa en eskisi. Boylece son
## AUTO_SLOTS otomatik kayit hep elde kalir; biri bozuksa digeri yuklenir.
static func next_auto_path() -> String:
	var oldest := ""
	var oldest_at := 0
	for i in AUTO_SLOTS:
		var p := DIR + AUTO_PREFIX + str(i + 1) + ".json"
		if not FileAccess.file_exists(p):
			return p
		var at := int(read(p).get("saved_unix", 0))
		if oldest == "" or at < oldest_at:
			oldest = p
			oldest_at = at
	return oldest


## Kayit dosyasinin icerigi.
static func capture(sim: Sim, rep: Replay) -> Dictionary:
	return {
		"format": FORMAT,
		"saved_unix": int(Time.get_unix_time_from_system()),
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"tick": sim.tick,
		"replay": rep.to_dict(),
		"state": sim.to_dict(),
	}


## Guvenli yazma: once .tmp dosyasina, sonra yerine tasima. Yazma yarida
## kesilirse (mobilde uygulama oldurulurse) eski kayit saglam kalir.
## Bos dize = basari, aksi halde hata metni.
static func write(path: String, data: Dictionary) -> String:
	var dir_err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if dir_err != OK and dir_err != ERR_ALREADY_EXISTS:
		return "klasör açılamadı (%s)" % error_string(dir_err)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "dosya açılamadı (%s)" % error_string(FileAccess.get_open_error())
	f.store_string(JSON.stringify(data))
	f.close()
	if FileAccess.file_exists(path):
		var rm := DirAccess.remove_absolute(path)
		if rm != OK:
			return "eski kayıt silinemedi (%s)" % error_string(rm)
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		return "kayıt yerine taşınamadı (%s)" % error_string(err)
	return ""


## Dosyayi okur. Bulunamaz, bozuk ya da bicimi farkliysa bos sozluk doner.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	# JSON.parse_string bozuk dosyada motor hatasi basar; bozuk kayit ise
	# beklenen bir durum (yazarken kesilmis olabilir), sessizce reddedilir.
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {}
	if int(parsed.get("format", 0)) != FORMAT:
		return {}
	return parsed


## En yeni gecerli kayit (elle ya da otomatik). Yoksa bos dize.
static func latest() -> String:
	var best := ""
	var best_at := -1
	for p in all_paths():
		var at := int(read(p).get("saved_unix", -1))
		if at > best_at:
			best = p
			best_at = at
	return best


static func all_paths() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(DIR)
	if dir == null:
		return out
	for name in dir.get_files():
		if name.ends_with(".json"):
			out.append(DIR + name)
	out.sort()
	return out


## Kayittan kosuyu kurar. content_hash yukleyen oyunun icerik ozetidir.
static func restore(content: ContentDb, content_hash: String, data: Dictionary) -> Loaded:
	var out := Loaded.new()
	if data.is_empty():
		out.error = "kayıt okunamadı ya da biçimi eski"
		return out
	var rep := Replay.from_dict(data.get("replay", {}))
	if rep.scenario_id != content.scenario.id:
		out.error = "kayıt başka bir senaryoya ait (%s)" % rep.scenario_id
		return out
	var sim := Sim.from_dict(content, data.get("state", {}))
	if sim == null:
		out.error = "kayıttaki durum bu oyun sürümüyle kurulamıyor"
		return out
	if rep.content_hash != content_hash:
		out.content_changed = true
		rep.verifiable = false
		# Bundan sonraki eylemler yeni icerige gore; ozet de onu gostersin.
		rep.content_hash = content_hash
	out.sim = sim
	out.replay = rep
	out.tick = sim.tick
	return out


## Eylem listesini tick 0'dan kayit anina kadar kosturur. Kayittaki durumla
## ayni parmak izini vermeli; vermiyorsa ya determinizm ya da durum kaydi
## bozuktur. Yavastir (kosu uzunluguyla dogrusal): testler ve araclar icin.
static func replay_to_save_point(content: ContentDb, data: Dictionary) -> Sim:
	var rep := Replay.from_dict(data.get("replay", {}))
	var target := int(data.get("tick", 0))
	var sim := Sim.new(content, "", null, rep.start_id)
	var idx := 0
	while true:
		# Eylemler kaydedildikleri tick'te, o tick'in ilerlemesinden ONCE uygulanir
		# (Replay.execute ile ayni kural). Kayit anindaki eylemler de dahil.
		while idx < rep.actions.size() and int(rep.actions[idx]["tick"]) <= sim.tick:
			sim.apply_action(rep.actions[idx]["action"])
			idx += 1
		if sim.tick >= target:
			break
		var until := target
		if idx < rep.actions.size():
			until = mini(until, int(rep.actions[idx]["tick"]))
		if sim.advance(until - sim.tick) == 0:
			break
	return sim
