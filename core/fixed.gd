class_name Fixed
## Olcek sabitleri ve guvenli tamsayi aritmetigi.
##
## KURAL (docs/02, §3): Bu projede kayan nokta yasaktir. Tum miktarlar tamsayidir.
## Her buyuklugun tek bir ayrik olcegi vardir ve o olcek yalnizca burada tanimlanir.

## Kutle: 1 kg = 1000 birim (mili-kg).
const KG := 1000

## Enerji: 1 kWh = 1000 birim (Wh).
const KWH := 1000

## Zaman: 1 tick = 1 oyun-dakikasi.
const TICKS_PER_HOUR := 60

## Yorunge: LEO'da tam tur ~90 dakika, bunun ~35 dakikasi Dunya golgesinde.
## Tick olcegimiz dakika oldugu icin bu dogrudan 90 tick'lik bir dongu.
const ORBIT_TICKS := 90
const ORBIT_SUNLIT_TICKS := 55

## Irtifa: metre.
const METER := 1

## Yon adlari ve izgara karsiliklari. Izgarada x doguya, y guneye buyur.
const DIRS := ["n", "e", "s", "w"]


static func dir_delta_x(dir: String) -> int:
	match dir:
		"e": return 1
		"w": return -1
		_: return 0


static func dir_delta_y(dir: String) -> int:
	match dir:
		"s": return 1
		"n": return -1
		_: return 0


static func dir_opposite(dir: String) -> String:
	match dir:
		"n": return "s"
		"s": return "n"
		"e": return "w"
		"w": return "e"
		_: return ""


## Verilen tick gunes gorur mu? Yorunge dongusu deterministiktir; RNG icermez.
static func is_sunlit(tick: int) -> bool:
	return (tick % ORBIT_TICKS) < ORBIT_SUNLIT_TICKS


## Bolme her zaman tabana yuvarlar. Tamsayi bolmesi negatiflerde sifira dogru
## kirptigi icin dogru davranis tek bir yerde toplanir.
static func div_floor(a: int, b: int) -> int:
	var q := a / b
	if (a % b != 0) and ((a < 0) != (b < 0)):
		q -= 1
	return q


## Yukari yuvarlayan bolme (ornegin cevrim basina enerjiyi tick'e bolerken).
static func div_ceil(a: int, b: int) -> int:
	return -div_floor(-a, b)


## Miktari saatlik hiza cevirir: birim/tick -> birim/saat.
static func per_hour(amount: int, ticks: int) -> int:
	if ticks <= 0:
		return 0
	return div_floor(amount * TICKS_PER_HOUR, ticks)
