// Yorunge cizgisi: ekranda sabit kalinlikta serit. VERTEX noktanin kendisi,
// NORMAL yon, UV.x hangi yan (-1 / +1).

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, blend_mix;

uniform vec4 color : source_color = vec4(0.55, 0.65, 0.85, 0.4);
uniform float width_px = 2.0;

void vertex() {
	vec4 a = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec4 t = PROJECTION_MATRIX * vec4(mat3(MODELVIEW_MATRIX) * NORMAL, 0.0);
	vec2 dir = (t.xy * a.w - a.xy * t.w) * VIEWPORT_SIZE;
	float len = length(dir);
	if (a.w > 0.0 && len > 0.0) {
		dir /= len;
		a.xy += vec2(-dir.y, dir.x) * UV.x * width_px / VIEWPORT_SIZE * a.w;
	}
	POSITION = a;
}

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
