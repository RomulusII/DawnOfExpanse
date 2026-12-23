extends Node
## Kaydirmali pencerelerin icini parmakla (ya da fareyle) surukleyerek
## kaydirma, telefonda alisildigi gibi: dugmenin ustunden baslayan surukleme
## de kaydirir, dugmeye basilmis sayilmaz; birakinca liste bir sure kayar.
##
## Godot'nun ScrollContainer'i surukleyerek kaydirmayi yalnizca dokunmatik
## ekranda ve ici bos bir yere basilinca yapar; dugmeler basisi yutar. Bu dugum
## olaylari GUI'den once (_input) gorur, basilan yerin altindaki kaydirmali
## kutulari bulur ve esik asilinca kaydirmayi ustlenir.

const SLOP := 10.0              ## bundan az kayan basis dokunus sayilir (mantiksal piksel)
const FRICTION := 4.0           ## birakinca kayma hizinin sonme orani (1/sn)
const MIN_FLING := 40.0         ## bundan yavas birakis kaymaz (piksel/sn)

## Arayuzun koku: basilan nokta bunun altinda aranir.
var root: Control
## Dogruysa (onay penceresi, ana menu...) surukleme hic baslamaz.
var blocked: Callable = Callable()

var _pressed := false
var _press_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _chain: Array[ScrollContainer] = []   ## basilan noktadaki kaydirmali kutular, icten disa
var _hit: Control = null                   ## basilan noktadaki en ustteki kontrol
var _scroll: ScrollContainer = null        ## suruklenen kutu (null = surukleme yok)
var _vertical := true
var _pos := 0.0                            ## kutunun kesirli kaydirma degeri
var _samples: Array = []                   ## [zaman, konum] son hareketler (hiz icin)
var _fling := 0.0                          ## birakistan sonraki kayma hizi (piksel/sn)
var _fling_scroll: ScrollContainer = null


## Surukleme surup gidiyor mu (testler ve dokunus ayrimi icin).
func dragging() -> bool:
	return _scroll != null


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_begin(mb.position)
		else:
			_end()
	elif event is InputEventMouseMotion:
		if _pressed and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT):
			_move((event as InputEventMouseMotion).position)
	elif event is InputEventScreenDrag and _scroll != null:
		# Dokunmatikte ayni hareketin dokunus olayi: kutunun kendi
		# kaydirmasi da calismasin diye yutulur.
		get_viewport().set_input_as_handled()


func _begin(p: Vector2) -> void:
	_fling = 0.0
	_fling_scroll = null
	_pressed = false
	_scroll = null
	_chain.clear()
	if root == null or not root.is_visible_in_tree():
		return
	if blocked.is_valid() and bool(blocked.call()):
		return
	_hit = _pick(root, p)
	if _hit == null or _hit is ScrollBar or _hit is Slider or _hit is LineEdit or _hit is TextEdit:
		return
	# Kendi suruklemesi olan kontrol (sinir cubugu): hareket onundur, liste kaymaz.
	if _hit.has_meta("own_drag"):
		return
	var n: Node = _hit
	while n != null and n != root:
		if n is ScrollContainer:
			_chain.append(n)
		n = n.get_parent()
	if _chain.is_empty():
		return
	_pressed = true
	_press_pos = p
	_last_pos = p


func _move(p: Vector2) -> void:
	if _scroll == null:
		var d := p - _press_pos
		if d.length() < SLOP:
			return
		_vertical = absf(d.y) >= absf(d.x)
		_scroll = _choose(_vertical)
		if _scroll == null:
			# Bu yonde kayacak kutu yok: GUI olaylari kendisi isler.
			_vertical = not _vertical
			_scroll = _choose(_vertical)
		if _scroll == null:
			_pressed = false
			return
		_cancel_press()
		_pos = float(_scroll.scroll_vertical if _vertical else _scroll.scroll_horizontal)
		_samples.clear()
		_last_pos = p
	var step := (p - _last_pos).y if _vertical else (p - _last_pos).x
	_last_pos = p
	_apply(_scroll, -step)
	var now := Time.get_ticks_msec() * 0.001
	_samples.append([now, p.y if _vertical else p.x])
	while _samples.size() > 2 and now - float(_samples[0][0]) > 0.1:
		_samples.pop_front()
	get_viewport().set_input_as_handled()


func _end() -> void:
	if _scroll != null and _samples.size() >= 2:
		var a: Array = _samples[0]
		var b: Array = _samples[_samples.size() - 1]
		var dt := float(b[0]) - float(a[0])
		var age := Time.get_ticks_msec() * 0.001 - float(b[0])
		if dt > 0.005 and age < 0.08:
			var v := -(float(b[1]) - float(a[1])) / dt
			if absf(v) >= MIN_FLING:
				_fling = v
				_fling_scroll = _scroll
	_pressed = false
	_scroll = null
	_chain.clear()
	_hit = null


func _process(delta: float) -> void:
	if _fling_scroll == null:
		return
	if not is_instance_valid(_fling_scroll) or not _fling_scroll.is_visible_in_tree() or absf(_fling) < MIN_FLING * 0.5:
		_fling_scroll = null
		return
	var before := _fling_scroll.scroll_vertical if _vertical else _fling_scroll.scroll_horizontal
	_apply(_fling_scroll, _fling * delta)
	var after := _fling_scroll.scroll_vertical if _vertical else _fling_scroll.scroll_horizontal
	if after == before and absf(_fling * delta) >= 1.0:
		_fling_scroll = null    # kenara dayandi
		return
	_fling *= exp(-FRICTION * delta)


## Kutuyu `amount` piksel kaydirir (kesir birikir, sinirda durur).
func _apply(sc: ScrollContainer, amount: float) -> void:
	var bar: ScrollBar = sc.get_v_scroll_bar() if _vertical else sc.get_h_scroll_bar()
	var top := maxf(0.0, bar.max_value - bar.page)
	_pos = clampf(_pos + amount, 0.0, top)
	if _vertical:
		sc.scroll_vertical = roundi(_pos)
	else:
		sc.scroll_horizontal = roundi(_pos)


## Bu yonde kayabilen en icteki kutu.
func _choose(vertical: bool) -> ScrollContainer:
	for sc in _chain:
		if not is_instance_valid(sc):
			continue
		var mode := sc.vertical_scroll_mode if vertical else sc.horizontal_scroll_mode
		if mode == ScrollContainer.SCROLL_MODE_DISABLED:
			continue
		var bar: ScrollBar = sc.get_v_scroll_bar() if vertical else sc.get_h_scroll_bar()
		if bar.max_value - bar.page > 1.0:
			return sc
	return null


## Basilan dugme kaydirma baslayinca birakilinca tetiklenmesin: dugmeyi bir
## anlik devre disi birakmak basisini iptal eder (BaseButton.set_disabled).
func _cancel_press() -> void:
	var n: Node = _hit
	while n != null and n != _scroll:
		if n is BaseButton:
			var b := n as BaseButton
			if not b.disabled:
				b.disabled = true
				b.disabled = false
			break
		n = n.get_parent()


## Noktadaki en ustte cizilen, fareyi alan kontrol (Godot'nun secimine yakin:
## sonra cizilen once, kirpan kutunun disindaki cocuklar sayilmaz).
static func _pick(c: Control, p: Vector2) -> Control:
	if not c.visible:
		return null
	var inside := c.get_global_rect().has_point(p)
	if c.clip_contents and not inside:
		return null
	for i in range(c.get_child_count() - 1, -1, -1):
		var ch := c.get_child(i) as Control
		if ch == null or ch.top_level:
			continue
		var hit := _pick(ch, p)
		if hit != null:
			return hit
	if inside and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return c
	return null
