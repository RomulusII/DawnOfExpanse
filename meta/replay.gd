class_name Replay
extends RefCounted
## [4] Kosu kaydi: (seed, [(tick, eylem), ...]).
##
## Determinizmin varlik sebebi budur: skor guvenilmez, replay guvenilir.
## Sunucu ileride gonderilen skoru kabul etmez, replay'i headless yeniden
## kosturup dogrular (docs/02, §6).

var scenario_id: String = ""
var seed_value: int = 0
## Baslangic duzeni (scenario.json "starts"; bos = base_start, eski kayitlar).
var start_id: String = ""
## Kosunun basladigi icerigin ozeti (ContentLoader.content_hash).
var content_hash: String = ""
## Kosu bastan sona tek bir icerikle mi oynandi? Kayit baska bir icerikle
## yuklenirse eylem listesi artik o kosuyu uretmez; skor dogrulanamaz.
var verifiable: bool = true
var actions: Array = []          ## [{ "tick": int, "action": Dictionary }]


func record(tick: int, action: Dictionary) -> void:
	actions.append({ "tick": tick, "action": action })


func to_dict() -> Dictionary:
	return {
		"scenario_id": scenario_id,
		"seed": seed_value,
		"start_id": start_id,
		"content_hash": content_hash,
		"verifiable": verifiable,
		"actions": actions,
	}


static func from_dict(d: Dictionary) -> Replay:
	var r := Replay.new()
	r.scenario_id = String(d.get("scenario_id", ""))
	r.seed_value = int(d.get("seed", 0))
	r.start_id = String(d.get("start_id", ""))
	r.content_hash = String(d.get("content_hash", ""))
	r.verifiable = bool(d.get("verifiable", true))
	for entry in d.get("actions", []):
		r.actions.append({
			"tick": int(entry.get("tick", 0)),
			"action": entry.get("action", {}),
		})
	return r


func save_to(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "  "))
	return true


static func load_from(path: String) -> Replay:
	if not FileAccess.file_exists(path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return null
	return Replay.from_dict(parsed)


## Kaydi bastan kosturur. Skor dogrulamasinin ve determinizm testlerinin cekirdegi.
## Eylemler, kaydedildikleri tick'te ve o tick'in ilerlemesinden ONCE uygulanir.
static func execute(content: ContentDb, rep: Replay, max_ticks: int) -> Sim:
	var sim := Sim.new(content, "", null, rep.start_id)
	var idx := 0
	while sim.tick < max_ticks:
		while idx < rep.actions.size() and int(rep.actions[idx]["tick"]) <= sim.tick:
			sim.apply_action(rep.actions[idx]["action"])
			idx += 1
		var until := max_ticks
		if idx < rep.actions.size():
			until = mini(until, int(rep.actions[idx]["tick"]))
		if sim.advance(until - sim.tick) == 0:
			break    # yorungeden dustu
	return sim
