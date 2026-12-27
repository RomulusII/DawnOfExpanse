// Gunes (kusak ve Gunes sistemi seviyeleri): kameraya bakan disk ve parilti.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, blend_add;

uniform float alpha = 1.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0;          // 1 = dortgenin kenari; disk 0,2
	float disc = smoothstep(0.215, 0.19, r);
	float g = pow(max(1.0 - r, 0.0), 3.0) * 0.55;
	ALBEDO = (vec3(1.0, 0.92, 0.68) * disc + vec3(1.0, 0.72, 0.3) * g) * alpha;
}
