class_name Climbs
extends RefCounted
## Новая волна на парящем острове вылезает из тумана через обрыв. Только картинка: расчёт вылазки об этом не знает.

const TIME := 1.7       ## секунд от первого рывка до места в строю
const FAR := 7.0        ## стоящие дальше от края не лезут, а появляются как на обычном острове

var of: Dictionary = {}    ## враг -> [какая часть пути пройдена, откуда лезет, кромка]


func start(so: Sortie, rigs: Dictionary) -> void:
	if so.data.rim.is_empty():
		return
	var i := 0
	for b: Body in so.foes:
		if rigs.has(b):
			continue
		var out := (b.pos - so.camp).normalized()
		var edge := b.pos
		while Geometry2D.is_point_in_polygon(edge, so.data.rim) and edge.distance_to(b.pos) < FAR:
			edge += out * 0.15
		if edge.distance_to(b.pos) >= FAR:
			continue
		var top := maxf(so.data.height_at(edge - out * 0.6), 0.05)
		of[b] = [-0.13 * i, Vector3(edge.x + out.x * 0.3, top - 2.0, edge.y + out.y * 0.3), Vector3(edge.x, top, edge.y)]
		i += 1


func pose(b: Body, r: HeroRig, xf: Transform3D, dt: float) -> Transform3D:
	var c: Array = of[b]
	c[0] += dt / TIME * (4.0 if b.act != "" or b.flash > 0.0 or b.dead else 1.0)   # к драке надо успеть
	var k: float = c[0]
	if k >= 1.0:
		of.erase(b)
		return xf
	var low: Vector3 = c[1]
	var edge: Vector3 = c[2]
	if k >= 0.55:
		xf.origin = Vector3(low.x, edge.y, low.z).lerp(xf.origin, smoothstep(0.55, 1.0, k))
		return xf
	var up := clampf(k / 0.55, 0.0, 1.0)
	var reach := sin(up * 14.0) * 0.12   # руки перехватывают по очереди
	var g := HeroRig.rest(r.style)
	g[HeroRig.HAND_R] = Vector3(-0.13, 0.55 + reach, 0.2)
	g[HeroRig.HAND_L] = Vector3(0.13, 0.55 - reach, 0.2)
	g[HeroRig.FOOT_R] = Vector3(-0.08, 0.12 - reach * 0.8, 0.12)
	g[HeroRig.FOOT_L] = Vector3(0.08, 0.12 + reach * 0.8, 0.12)
	r.goal = g
	return Transform3D(Basis(Vector3.UP, atan2(edge.x - low.x, edge.z - low.z)), Vector3(low.x, lerpf(low.y, edge.y, up), low.z))
