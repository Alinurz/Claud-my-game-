extends MeshInstance3D
## Лодка покачивается на волнах.

var _base: Transform3D
var _t := 0.0


func _ready() -> void:
	_base = transform
	_t = position.x * 3.0


func _process(dt: float) -> void:
	_t += dt
	var tilt := Basis.from_euler(Vector3(sin(_t * 1.1) * 0.06, sin(_t * 0.37) * 0.05, sin(_t * 0.8) * 0.04))
	transform = Transform3D(_base.basis * tilt, _base.origin + Vector3(0, sin(_t * 0.95) * 0.04, 0))
