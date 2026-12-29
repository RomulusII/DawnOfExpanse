extends TestCase
## Kisa sayi yazimi (game/numfmt.gd; Akin, 2026-12-29): ekranda dort basamaktan
## uzun sayi yok. 9999'a dek oldugu gibi, ustunde uc anlamli basamak ve ek;
## asagi yuvarlanir. Kutle, guc ve enerji birimin buyuguyle yazilir.


func expected_stages() -> Array[String]:
	return ["adet", "kutle", "guc", "cift", "sinir"]


func run() -> void:
	_test_count()
	_test_mass()
	_test_power()
	_test_pair()
	_test_limits()


func _test_count() -> void:
	var want := {
		0: "0", 7: "7", 999: "999", 1000: "1000", 1234: "1234", 9999: "9999",
		10000: "10k", 10049: "10k", 10100: "10,1k", 12345: "12,3k", 12399: "12,3k", 99999: "99,9k",
		100000: "100k", 123456: "123k", 999999: "999k",
		1000000: "1M", 1009999: "1M", 1010000: "1,01M", 1234567: "1,23M", 1200000: "1,2M", 84000000: "84M",
		999999999: "999M", 1000000000: "1Mr", 29454711372: "29,4Mr", 462096: "462k",
		1000000000000: "1Tr", 5670000000000: "5,67Tr",
		-5: "-5", -9999: "-9999", -12345: "-12,3k", -1234567: "-1,23M",
	}
	for v: int in want.keys():
		eq(NumFmt.short(v), String(want[v]), "kisa sayi yanlis: %d" % v)
	# Ek listesi bitince son ekte kalir.
	eq(NumFmt.short(12345000000000000), "12345Tr", "trilyonun ustu son ekte kalmadi")
	# Tam yazim: yalniz satin alma onaylarinda.
	eq(NumFmt.exact(0), "0", "tam sayi yanlis")
	eq(NumFmt.exact(999), "999", "tam sayi yanlis")
	eq(NumFmt.exact(1000), "1.000", "tam sayi yanlis")
	eq(NumFmt.exact(29454711372), "29.454.711.372", "tam sayi yanlis")
	eq(NumFmt.exact(-1234567), "-1.234.567", "eksi tam sayi yanlis")
	stage_done("adet")


func _test_mass() -> void:
	# Ic birim gram, gosterim kg'dan baslar.
	var want := {
		0: "0 kg", 5: "0 kg", 20: "0,02 kg", 500: "0,5 kg", 1000: "1 kg", 1500: "1,5 kg", 9000: "9 kg",
		12340: "12,3 kg", 120000: "120 kg", 999999: "999 kg", 5000000: "5000 kg", 9999999: "9999 kg",
		10000000: "10 t", 12345678: "12,3 t", 780302072: "780 t", 1217842985: "1,21 kt",
		12500000000: "12,5 kt", 1000000000000: "1 Mt", -12345678: "-12,3 t",
	}
	for v: int in want.keys():
		eq(NumFmt.short(v, 1000, NumFmt.MASS), String(want[v]), "kutle yanlis: %d g" % v)
	# Ton tabanli (gemi, istasyon kutlesi): ic birim gram.
	eq(NumFmt.short(12500000, 1000000, NumFmt.TONS), "12,5 t", "ton yanlis")
	eq(NumFmt.short(3200000, 1000000, NumFmt.TONS), "3,2 t", "ton yanlis")
	eq(NumFmt.short(12500000000, 1000000, NumFmt.TONS), "12,5 kt", "kiloton yanlis")
	eq(NumFmt.short(9999000000, 1000000, NumFmt.TONS), "9999 t", "dort basamakli ton yanlis")
	stage_done("kutle")


func _test_power() -> void:
	# Wh / tick x 60 / 1000 = kW.
	eq(NumFmt.short(100 * 60, 1000, NumFmt.POWER), "6 kW", "guc yanlis")
	eq(NumFmt.short(5 * 60, 1000, NumFmt.POWER), "0,3 kW", "kucuk guc yanlis")
	eq(NumFmt.short(82271000, 1000, NumFmt.POWER), "82,2 MW", "megavat yanlis")
	eq(NumFmt.short(9999000, 1000, NumFmt.POWER), "9999 kW", "dort basamakli kW yanlis")
	eq(NumFmt.short(1500000000, 1000, NumFmt.POWER), "1,5 GW", "gigavat yanlis")
	# Enerji: ic birim Wh, gosterim kWh'tan baslar.
	eq(NumFmt.short(50000, 1000, NumFmt.ENERGY), "50 kWh", "enerji yanlis")
	eq(NumFmt.short(500, 1000, NumFmt.ENERGY), "0,5 kWh", "kucuk enerji yanlis")
	eq(NumFmt.short(125000000, 1000, NumFmt.ENERGY), "125 MWh", "megavatsaat yanlis")
	stage_done("guc")


func _test_pair() -> void:
	# Iki deger tek birimle; birim buyuk olana gore.
	eq(NumFmt.pair(82271000, 93240000, 1000, NumFmt.POWER), "82,2 / 93,2 MW", "cift yanlis")
	eq(NumFmt.pair(950000, 1200000, 1000, NumFmt.POWER), "950 / 1200 kW", "kucuk cift yanlis")
	eq(NumFmt.pair(50000, 93240000, 1000, NumFmt.POWER), "0,05 / 93,2 MW", "kucuk + buyuk cift yanlis")
	eq(NumFmt.pair(93240000, 50000, 1000, NumFmt.POWER), "93,2 / 0,05 MW", "buyuk + kucuk cift yanlis")
	eq(NumFmt.pair(0, 0, 1000, NumFmt.POWER), "0 / 0 kW", "bos cift yanlis")
	eq(NumFmt.pair(120000, 800000, 1000, NumFmt.MASS, "/"), "120/800 kg", "ayracli cift yanlis")
	eq(NumFmt.pair(12345, 462096), "12,3 / 462k", "ek de ortak: adet cifti yanlis")
	stage_done("cift")


## Hicbir deger dort basamaktan uzun yazilmaz (ek listesinin icinde) ve yazilan
## deger gercegi asmaz.
func _test_limits() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	for i in 4000:
		var digits_n := rng.randi_range(1, 15)
		var v := rng.randi_range(0, 9)
		for _j in digits_n - 1:
			v = v * 10 + rng.randi_range(0, 9)
		var text := NumFmt.short(v)
		var k := NumFmt.step(v, 1, NumFmt.COUNT.size())
		var body := text.trim_suffix(NumFmt.COUNT[k])
		var n_digits := body.replace(",", "").length()
		if n_digits > 4:
			check(false, "dort basamaktan uzun: %d -> %s" % [v, text])
			break
		# Yazilan deger gercegi asmaz ve en cok bir son basamak eksiktir.
		var shown := int(float(body.replace(",", ".")) * 1000.0 + 0.5)    # binde
		var scale := 1
		for _j in k:
			scale *= 1000
		var real_pm := v / scale * 1000 + (v % scale) * 1000 / scale if scale > 1 else v * 1000
		if shown > real_pm:
			check(false, "yazilan gercegi asiyor: %d -> %s" % [v, text])
			break
		var unit_pm := 10 if body.contains(",") and body.split(",")[1].length() == 2 else (100 if body.contains(",") else 1000)
		var slack := unit_pm if body.contains(",") or k == 0 else (1000 if n_digits >= 3 else (100 if n_digits == 2 else 10))
		if real_pm - shown >= slack:
			check(false, "fazla yuvarlandi: %d -> %s" % [v, text])
			break
	check(true, "rastgele sayilar")
	stage_done("sinir")
