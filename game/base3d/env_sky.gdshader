// [3] Yansima ve ortam isigi icin sade gok: ustte uzay karasi, altta parlak
// mavi Dunya, bir de gunes. Metal yuzeyler (altin folyo, celik) buna bakarak
// parlar. Gorunen arka plan bu degildir (bkz. earth_backdrop.gdshader); bu gok
// yalnizca golge evresine girip cikarken degisir, yani yansima haritasi
// neredeyse hic yeniden hesaplanmaz.

shader_type sky;

uniform vec3 sun_dir = vec3(-0.55, 0.62, 0.56);
uniform float daylight : hint_range(0.0, 1.0) = 1.0;

void sky() {
	vec3 d = normalize(EYEDIR);
	float day = mix(0.06, 1.0, daylight);
	vec3 c = vec3(0.002, 0.003, 0.006);
	float below = smoothstep(-0.32, -0.42, d.y);
	vec3 earth = mix(vec3(0.5, 0.7, 1.1), vec3(0.12, 0.24, 0.42), smoothstep(-0.35, -1.0, d.y));
	c = mix(c, earth * day, below);
	c += vec3(1.0, 0.97, 0.9) * pow(max(dot(d, normalize(sun_dir)), 0.0), 900.0) * 60.0 * daylight;
	COLOR = c;
}
