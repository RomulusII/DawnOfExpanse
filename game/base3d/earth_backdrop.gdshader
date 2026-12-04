// [3] 400 km asagida Dunya, yildizlar ve gunes — kameraya bagli arka plan levhasi.
//
// Us ~100 m genisliginde, Dunya 6371 km yaricapinda: bu olcekte Dunya'yi
// "sonsuzda" cizmek paralaks acisindan kusursuzdur ve sahnede devasa bir kure
// tasimaktan cok daha ucuzdur. Her piksel yalnizca bakis yonunden hesaplanir.
//
// Neden gok (sky) shader'i degil: gok degisince yansima kup haritasi yeniden
// hesaplanir. Dunya surekli kaydigi icin bu her kare olurdu. Bunun yerine
// Dunya kameranin uzak duzlemine yakin bir levhaya cizilir; yansima/ortam
// isigi ayri, neredeyse hic degismeyen basit bir goktan gelir (env_sky).
//
// Telefon butcesi: kara/bulut gurultusu her karede uretilmez, onceden uretilmis
// iki doku birkac olcekte orneklenir (6-7 doku okumasi, dongu yok).

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

varying vec3 world_pos;

uniform sampler2D land_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform vec3 sun_dir = vec3(-0.55, 0.62, 0.56);
uniform float earth_radius = 6371.0;   // km
uniform float altitude = 400.0;        // km
uniform float spin = 0.0;              // yer izinin kaymasi (radyan)
uniform float cloud_drift = 0.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;   // 0 = Dunya'nin golgesinde


float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 stars(vec3 d) {
	vec3 q = floor(d * 420.0);
	float h = hash13(q);
	float s = smoothstep(0.9975, 1.0, h);
	return vec3(0.75, 0.8, 1.0) * s * 1.6;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(world_pos - CAMERA_POSITION_WORLD);
	vec3 L = normalize(sun_dir);
	float R = earth_radius;
	vec3 C = vec3(0.0, -(R + altitude), 0.0);

	float b = dot(d, C);                 // gozden merkeze izdusum
	float c2 = dot(C, C) - b * b;        // isinin merkeze en yakin uzakliginin karesi
	float closest = sqrt(max(c2, 0.0));
	float disc = R * R - c2;
	vec3 col = vec3(0.0);
	float day = mix(0.035, 1.0, daylight);

	if (b > 0.0 && disc > 0.0) {
		// --- Dunya yuzeyi
		float t = b - sqrt(disc);
		vec3 P = d * t;
		vec3 N = normalize(P - C);
		// Yer kuresi koordinati: ussun alti ekvatorda, spin dogu-bati kaydirir.
		float lon = atan(N.x, N.y) + spin;
		float lat = asin(clamp(N.z, -1.0, 1.0));
		vec2 uv = vec2(lon / TAU, lat / 3.14159265 + 0.5);

		float h = texture(land_tex, uv).r * 0.55
			+ texture(land_tex, uv * 4.0).r * 0.27
			+ texture(land_tex, uv * 16.0).r * 0.12;
		float land = smoothstep(0.5, 0.525, h);
		vec3 ocean = mix(vec3(0.004, 0.022, 0.07), vec3(0.02, 0.11, 0.2), smoothstep(0.4, 0.5, h));
		vec3 lc = mix(vec3(0.07, 0.12, 0.04), vec3(0.24, 0.2, 0.12), smoothstep(0.53, 0.63, h));
		float dry = smoothstep(0.55, 0.7, texture(cloud_tex, uv * 2.0 + 0.37).r);
		lc = mix(lc, vec3(0.52, 0.4, 0.26), dry * 0.75);
		vec3 surf = mix(ocean, lc, land);

		vec2 cuv = uv + vec2(cloud_drift, 0.0);
		float cl = texture(cloud_tex, cuv * 3.0).r * 0.6 + texture(cloud_tex, cuv * 11.0).r * 0.4;
		cl = smoothstep(0.5, 0.72, cl) * 0.92;

		float dif = max(dot(N, L), 0.0) * day;
		vec3 V = -d;
		float sp = pow(max(dot(N, normalize(L + V)), 0.0), 90.0) * 0.9 * (1.0 - land) * (1.0 - cl) * day;
		col = surf * dif * 1.7 + sp * vec3(1.0, 0.95, 0.85);
		col = mix(col, vec3(0.96) * (dif * 1.25 + 0.01), cl);
		// Gece tarafinda sehir isiklari (golge evresinde Dunya hic kararmasin).
		float lights = land * (1.0 - cl) * smoothstep(0.7, 0.74, texture(land_tex, uv * 37.0).r) * smoothstep(0.54, 0.6, h);
		col += vec3(1.0, 0.72, 0.38) * lights * (1.0 - daylight) * 0.12;

		float mu = max(dot(N, V), 0.0);
		float hz = pow(1.0 - mu, 2.2);
		col += vec3(0.02, 0.05, 0.12) * dif;
		col = mix(col, vec3(0.3, 0.52, 1.0) * (dif * 0.95 + 0.03 * day), clamp(hz * 0.8 + 0.03, 0.0, 1.0));
	} else {
		// --- Uzay: yildizlar + ufukta atmosfer halkasi
		col = stars(d) * (1.0 - 0.85 * daylight * smoothstep(0.9, 1.0, dot(d, L)));
		float hgt = (b > 0.0) ? closest - R : length(C) - R;
		float g = exp(-max(hgt, 0.0) / 16.0) * 0.9 + exp(-max(hgt, 0.0) / 4.0) * 0.6;
		vec3 limb = mix(vec3(0.25, 0.5, 1.0), vec3(0.7, 0.85, 1.0), exp(-max(hgt, 0.0) / 5.0));
		col += limb * g * (0.15 + 0.85 * day) * 0.8;
	}

	// Gunes diski — golgede gorunmez.
	float sd = max(dot(d, L), 0.0);
	col += vec3(1.0, 0.97, 0.9) * (pow(sd, 1600.0) * 40.0 + pow(sd, 60.0) * 0.06) * daylight;

	ALBEDO = col;
}
