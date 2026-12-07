class_name DetRng
extends RefCounted
## Seed'li deterministik rastgele sayi ureteci.
##
## Motorun kendi ureteci KULLANILMAZ: surumler arasi algoritma degisikligi
## skorlari gecersiz kilabilir. 32-bit LCG; carpim 2^53'un altinda kaldigi icin
## tasma davranisina bagimli degildir.

const _MASK := 0xFFFFFFFF
const _MULT := 1664525
const _INCR := 1013904223

var _state: int

func _init(seed_value: int = 0) -> void:
	_state = seed_value & _MASK

## Siradaki ham degeri dondurur [0, 2^32).
func next() -> int:
	_state = (_state * _MULT + _INCR) & _MASK
	return _state

## [lo, hi] arasinda kapali aralikta deterministik tamsayi. LCG'nin dusuk
## bitlerinin periyodu kisadir (en dusuk bit her adimda doner); bu yuzden ust
## 24 bit kullanilir, yoksa ardisik cekilisler birbirine benzer.
func next_range(lo: int, hi: int) -> int:
	if hi <= lo:
		return lo
	return lo + ((next() >> 8) % (hi - lo + 1))

## Kaydedilebilir durum (replay ve testler icin).
func get_state() -> int:
	return _state

func set_state(value: int) -> void:
	_state = value & _MASK
