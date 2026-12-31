class_name Wear
extends RefCounted
## Чем ходили и дрались, то на земле и осталось: карта вытоптанного и выжженного поверх острова.
## Земля берёт отсюда голую почву (ground.gdshader), трава и кусты приминаются (surface.gdshader).
## Одна картинка на весь остров, поэтому следов может быть сколько угодно, а рисовать дороже не становится.

const TEXEL := 0.14                ## сторона точки карты на малом острове, метры
const EVERY := 0.12                ## не чаще раза в столько секунд карта уходит в видеопамять

var texture: ImageTexture
var _origin := Vector2.ZERO
var _texel := TEXEL
var _w := 0
var _h := 0
var _b := PackedByteArray()        ## по два байта на точку: вытоптано, выжжено
var _dirty := false
var _wait := 0.0


func setup(d: IslandData) -> void:
	_origin = d.map_origin
	_texel = TEXEL * d.reach
	_w = ceili(d.map_size.x / _texel)
	_h = ceili(d.map_size.y / _texel)
	_b.resize(_w * _h * 2)
	texture = ImageTexture.create_from_image(_image())


## Давит землю кругом: в середине на k, к краю слабее. burn: вместо этого выжигает.
func press(p: Vector2, r: float, k: float, burn := false) -> void:
	var q := (p - _origin) / _texel - Vector2(0.5, 0.5)
	var n := maxf(r / _texel, 0.75)
	for y in range(maxi(ceili(q.y - n), 0), mini(floori(q.y + n), _h - 1) + 1):
		for x in range(maxi(ceili(q.x - n), 0), mini(floori(q.x + n), _w - 1) + 1):
			var l := Vector2(x, y).distance_to(q) / n
			if l < 1.0:
				var i := (y * _w + x) * 2 + int(burn)
				_b[i] = mini(255, _b[i] + int(255.0 * k * (1.0 - l * l)))
	_dirty = true


func at(p: Vector2) -> float:
	var q := Vector2i(((p - _origin) / _texel).floor())
	return _b[(q.y * _w + q.x) * 2] / 255.0 if q.x >= 0 and q.y >= 0 and q.x < _w and q.y < _h else 0.0


func present(dt: float) -> void:
	_wait -= dt
	if _dirty and _wait <= 0.0:
		_wait = EVERY
		_dirty = false
		texture.update(_image())


func _image() -> Image:
	return Image.create_from_data(_w, _h, false, Image.FORMAT_RG8, _b)
