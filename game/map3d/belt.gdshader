// Asteroit kusagi: her nokta kendi yorungesinde doner (Kepler: uzaktaki yavas).
// VERTEX = (uzaklik AU, baslangic acisi, egim payi). Tek cizim cagrisi.

shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_never, blend_mix;

uniform float days = 0.0;
uniform float size_px = 2.0;
uniform vec4 color : source_color = vec4(0.78, 0.69, 0.56, 0.7);

void vertex() {
	float a = VERTEX.x;
	float ang = VERTEX.y + days * 0.01720210 / (a * sqrt(a));
	float h = VERTEX.z * sin(ang * 1.0 + VERTEX.y * 7.0);
	VERTEX = vec3(cos(ang) * a, h * a, -sin(ang) * a);
	POINT_SIZE = size_px;
}

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
