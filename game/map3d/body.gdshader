// Haritadaki kure (Dunya, gezegenler, asteroitler): Gunes yonunden isik.
// Kuzey yerel +y, boylam 0 yerel +z.

shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool use_tex = false;
uniform vec3 color : source_color = vec3(0.5);
uniform vec3 sun_dir = vec3(1.0, 0.0, 0.0);  // sahnede
uniform float night = 0.03;                  // karanlik yuzun isigi (kucuk simgede yuksek)
uniform float bands = 0.0;                   // Jupiter, Saturn kusaklari
uniform vec3 air : source_color = vec3(0.0); // atmosfer kenari

varying vec3 n_obj;
varying vec3 n_world;
varying vec3 to_cam;

void vertex() {
	n_obj = NORMAL;
	n_world = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	to_cam = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(n_world);
	vec3 col = color;
	if (use_tex) {
		vec3 o = normalize(n_obj);
		vec2 uv = vec2(atan(o.x, o.z) / TAU + 0.5, 0.5 - asin(clamp(o.y, -1.0, 1.0)) / PI);
		// Boylam dikisinde mip sicramasin.
		vec2 gx = dFdx(uv), gy = dFdy(uv);
		gx.x -= round(gx.x);
		gy.x -= round(gy.x);
		col = textureGrad(tex, uv, gx, gy).rgb;
	}
	col *= 1.0 - bands * (0.5 + 0.5 * sin(normalize(n_obj).y * 22.0));
	float ndl = dot(n, sun_dir);
	float lit = max(ndl, 0.0) * 0.9 + 0.2 * smoothstep(-0.08, 0.25, ndl);
	float rim = pow(1.0 - max(dot(n, normalize(to_cam)), 0.0), 3.0);
	ALBEDO = col * (night + lit * 1.15) + air * rim * (0.08 + smoothstep(-0.1, 0.4, ndl));
}
