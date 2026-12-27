// Haritanin gogu: gercek yildiz haritasi, uzayda SABIT (yalniz kamera donunce
// kayar). Yakin seviyelerde (Dunya, Ay) Gunes de burada, gercek yonunde.
// Kameraya bagli levha: gok shader'i degil, cunku o yansima haritasini
// yeniden hesaplatirdi.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;

#include "res://game/base3d/star_sky.gdshaderinc"
uniform sampler2D star_tex : source_color, filter_linear, repeat_enable, hint_default_black;
uniform float star_low = -0.392699;
uniform mat3 star_turn = mat3(1.0);          // sahne -> yildiz haritasi (Ephem.star_basis)
uniform vec3 sun_dir = vec3(1.0, 0.0, 0.0);
uniform float sun_on = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(world_pos - CAMERA_POSITION_WORLD);
	// Samanyolu'nun pusu yazilari bogmasin: soluk zemin kisilir, yildizlar kalir.
	vec3 col = star_sky(star_tex, star_turn * d, star_low);
	float lum = max(col.r, max(col.g, col.b));
	col *= mix(0.1, 1.0, smoothstep(0.1, 0.45, lum));
	float sd = max(dot(d, sun_dir), 0.0);
	col += vec3(1.0, 0.97, 0.9) * (pow(sd, 1600.0) * 40.0 + pow(sd, 60.0) * 0.08) * sun_on;
	ALBEDO = col;
}
