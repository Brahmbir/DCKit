extends RefCounted

const _EPS := 0.0001


static func to_color(lum: float, chroma: float, hue: float, alpha := 1.0) -> Color:
	var rgb := _linear(lum, chroma, hue)
	if not _in_gamut(rgb):
		var lo := 0.0
		var hi := chroma
		for i in 12:
			var mid := (lo + hi) * 0.5
			if _in_gamut(_linear(lum, mid, hue)):
				lo = mid
			else:
				hi = mid
		rgb = _linear(lum, lo, hue)
	rgb = rgb.clamp(Vector3.ZERO, Vector3.ONE)
	return Color(rgb.x, rgb.y, rgb.z, alpha).linear_to_srgb()


## Returns Vector3(L, C, h): L 0..1, C ~0..0.4, h degrees.
static func from_color(col: Color) -> Vector3:
	var lin := col.srgb_to_linear()
	var l_ := _cbrt(0.4122214708 * lin.r + 0.5363325363 * lin.g + 0.0514459929 * lin.b)
	var m_ := _cbrt(0.2119034982 * lin.r + 0.6806995451 * lin.g + 0.1073969566 * lin.b)
	var s_ := _cbrt(0.0883024619 * lin.r + 0.2817188376 * lin.g + 0.6299787005 * lin.b)
	var lum := 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
	var a := 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
	var b := 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
	return Vector3(lum, sqrt(a * a + b * b), fposmod(rad_to_deg(atan2(b, a)), 360.0))


## Shift an existing colour in OKLCH space, e.g. adjust(c, 0.05) for a hover state.
static func adjust(col: Color, d_lum := 0.0, d_chroma := 0.0, d_hue := 0.0) -> Color:
	var v := from_color(col)
	return to_color(clampf(v.x + d_lum, 0.0, 1.0), maxf(v.y + d_chroma, 0.0), v.z + d_hue, col.a)


static func _linear(lum: float, chroma: float, hue: float) -> Vector3:
	var a := chroma * cos(deg_to_rad(hue))
	var b := chroma * sin(deg_to_rad(hue))
	var l_ := lum + 0.3963377774 * a + 0.2158037573 * b
	var m_ := lum - 0.1055613458 * a - 0.0638541728 * b
	var s_ := lum - 0.0894841775 * a - 1.2914855480 * b
	var l := l_ * l_ * l_
	var m := m_ * m_ * m_
	var s := s_ * s_ * s_
	return Vector3(
		4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
		-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
		-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
	)


static func _in_gamut(v: Vector3) -> bool:
	return (
		v.x >= -_EPS and v.x <= 1.0 + _EPS and v.y >= -_EPS
		and v.y <= 1.0 + _EPS and v.z >= -_EPS and v.z <= 1.0 + _EPS
	)


static func _cbrt(x: float) -> float:
	return pow(maxf(x, 0.0), 1.0 / 3.0)
