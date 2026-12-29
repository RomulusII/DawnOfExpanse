class_name NumFmt
## Kisa sayi (Akin, 2026-12-29): "4 basamaktan buyuk sayi olmayacak sekilde
## kompakt hale getirelim. 10.000 yerine 10k."
##
## Kural:
## - 9999'a dek sayi oldugu gibi yazilir, binlik nokta olmadan ("1.234"
##   ondalik sanilmasin).
## - Ustunde uc anlamli basamak ve bir ek: 10.000 -> "10k", 12.345 -> "12,3k",
##   123.456 -> "123k", 1.234.567 -> "1,23M".
## - Asagi yuvarlanir: ekranda eldekinden fazlasi gorunmez.
## - Para, adet, puan, is: k (bin), M (milyon), Mr (milyar), Tr (trilyon).
## - Kutle, guc, enerji: birimin kendi buyugu (kg -> t -> kt; kW -> MW -> GW).
##   "10t" on ton, "10m" on metre diye okunacagindan bunlarda harf eki yok.
##
## Deger num / den olarak verilir (kayan nokta yok): 1.217.842.985 gram icin
## short(1217842985, 1000, MASS) -> "1,21 kt".

const COUNT: Array[String] = ["", "k", "M", "Mr", "Tr"]
const MASS: Array[String] = [" kg", " t", " kt", " Mt", " Gt"]
const TONS: Array[String] = [" t", " kt", " Mt", " Gt"]
const POWER: Array[String] = [" kW", " MW", " GW", " TW"]
const ENERGY: Array[String] = [" kWh", " MWh", " GWh", " TWh"]

## Bunun altindaki sayi oldugu gibi yazilir.
const KEEP := 10000


## Degerin yazilacagi basamak: 0 = birimin kendisi, 1 = bin kati, 2 = milyon...
## En cok steps - 1 (ek listesi biterse son ekte kalir).
static func step(num: int, den: int, steps: int) -> int:
	var a := absi(num)
	if steps < 2 or a / den < KEEP:
		return 0
	var scale := den * 1000
	var k := 1
	while k < steps - 1 and a / scale >= 1000:
		scale *= 1000
		k += 1
	return k


## Degerin k. basamaktaki yazimi: en cok uc anlamli basamak, asagi yuvarlanir,
## sondaki sifirlar atilir ("12,3", "1,2", "10", "0,02").
static func digits(num: int, den: int, k: int) -> String:
	var a := absi(num)
	var scale := den
	for _i in k:
		scale *= 1000
	var whole := a / scale
	var rem := a % scale
	var text := str(whole)
	var places := 2 if whole < 10 else (1 if whole < 100 else 0)
	if rem > 0 and places > 0:
		var p := 100 if places == 2 else 10
		var frac := rem / (scale / p) if scale % p == 0 else rem * p / scale
		if frac > 0:
			var ft := str(frac).pad_zeros(places)
			while ft.ends_with("0"):
				ft = ft.substr(0, ft.length() - 1)
			text += "," + ft
	return "-" + text if num < 0 and text != "0" else text


## Kisa yazim: sayi + ek / birim.
static func short(num: int, den: int = 1, units: Array[String] = COUNT) -> String:
	var k := step(num, den, units.size())
	return digits(num, den, k) + units[k]


## Iki deger tek birimle: "82,2 / 93,2 MW". Birim buyuk olana gore secilir.
static func pair(a: int, b: int, den: int = 1, units: Array[String] = COUNT, sep := " / ") -> String:
	var k := maxi(step(a, den, units.size()), step(b, den, units.size()))
	return digits(a, den, k) + sep + digits(b, den, k) + units[k]


## Tam sayi, binlik noktayla: satin alma onaylarinda (ne odenecegi tam gorunsun).
static func exact(value: int) -> String:
	var text := str(absi(value))
	var out := ""
	while text.length() > 3:
		out = "." + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return ("-" if value < 0 else "") + text + out
