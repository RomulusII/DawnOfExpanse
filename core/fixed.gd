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
