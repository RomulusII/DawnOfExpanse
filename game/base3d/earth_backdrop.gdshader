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
// Dokular (docs/uzay-kaynaklari.md): NASA Blue Marble (gunduz), Black Marble
// (gece isiklari), bulut katmani ve NASA Deep Star Maps (yildizlar). Dunya
// dokulari yalniz +-band enlem seridini tasir: ekvator yorungesinden fazlasi
// gorunmez. Dusuk grafikte bulut ve gece katmani yuklenmez (use_layers).
// Piksel basina en cok 4 doku okumasi, dongu yok.

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

varying vec3 world_pos;

#include "res://game/base3d/star_sky.gdshaderinc"
uniform sampler2D day_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D night_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D star_tex : source_color, filter_linear, repeat_enable, hint_default_black;
uniform sampler2D moon_tex : source_color, filter_linear_mipmap, hint_default_white;
// Kucuk, oyunda uretilen gurultu: tam asagi bakinca 4K serit ~10 km/piksel
// kalir; ayrinti kara yuzeyine doku, bulut kenarlarina keskinlik verir.
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool use_layers = true;        // bulut + gece isiklari (dusuk grafikte kapali)
// Uzaktan bakis (guc ussu, GEO): serit yetmez, butun kure gorunur. globe acikken
// yuzey bu dokudan okunur; bulut ve gece katmani (serit dokulari) kullanilmaz.
uniform sampler2D globe_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_black;
uniform bool globe = false;
// Dunya'nin merkezinin yonu (sahne). Safak'ta tam asagi; guc ussunde egik:
// kure ussun arkasinda, varsayilan kamera acisinda gorunur.
uniform vec3 down = vec3(0.0, -1.0, 0.0);
uniform float band = 0.589049;         // Dunya seridinin yari genisligi (33.75 derece, radyan)
uniform float star_low = -0.392699;    // yildiz haritasinin alt enlemi (-22.5 derece)
uniform vec3 sun_dir = vec3(-0.55, 0.62, 0.56);
uniform float earth_radius = 6371.0;   // km
uniform float altitude = 400.0;        // km
uniform float spin = 0.0;              // yer izinin kaymasi (radyan)
uniform float cloud_drift = 0.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;   // 0 = Dunya'nin golgesinde
// Sahne yonu -> yildiz haritasi (Ephem: yorunge donusu + yil icindeki kayma).
// Gunes ve Ay yonu de ayni hesaptan gelir. moon_r: Ay'in aci yaricapi.
uniform mat3 star_turn = mat3(1.0);
uniform bool moon_on = false;
uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
uniform float moon_r = 0.03;


// Boylam dikisinde (u 1 -> 0) turev sicrar ve en kucuk mipmap secilir: ince
// bir cizgi gorunur. Iki farkli dikis yerli u'nun turevinden kucugu alinir.
void seam_grad(vec2 uv, out vec2 dx, out vec2 dy) {
	vec2 a = vec2(fract(uv.x), uv.y);
	vec2 b = vec2(fract(uv.x + 0.5) - 0.5, uv.y);
	dx = dFdx(a);
	dy = dFdy(a);
	vec2 bx = dFdx(b), by = dFdy(b);
	if (abs(bx.x) + abs(by.x) < abs(dx.x) + abs(dy.x)) {
		dx = bx;
		dy = by;
	}
}

// Buyutulen dokuda iki dogrusal orneklemin kirik gecisleri kare kare
// gorunur; doku pikseli icinde yumusak (smoothstep) gecis bunu giderir.
// Ek okuma yok.
vec4 sample_smooth(sampler2D t, vec2 uv, vec2 dx, vec2 dy) {
	vec2 size = vec2(textureSize(t, 0));
	vec2 p = vec2(fract(uv.x), uv.y) * size + 0.5;
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return textureGrad(t, (i + f - 0.5) / size, dx, dy);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(world_pos - CAMERA_POSITION_WORLD);
	vec3 L = normalize(sun_dir);
	float R = earth_radius;
	vec3 C = normalize(down) * (R + altitude);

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
		// Yer kuresi koordinati, istasyonun pusulasiyla: dogu +x, kuzey -z
		// (cell_to_world); ussun altinda N ~ +y. Boylam doguya (+x) artar;
		// spin artinca yer batiya (-x) kayar (us doguya ucar).
		// Eksenler Dunya'nin yonunden turer (down tam asagiyken: +y, +x, -z).
		vec3 zenith = -normalize(down);
		vec3 east = normalize(cross(zenith, vec3(0.0, 0.0, 1.0)));
		float lon = atan(dot(N, east), dot(N, zenith)) + spin;
		float lat = asin(clamp(dot(N, cross(zenith, east)), -1.0, 1.0));
		vec2 uv = vec2(lon / TAU + 0.5, globe ? 0.5 - lat / PI : clamp((band - lat) / (2.0 * band), 0.0, 1.0));
		vec2 gx, gy;
		seam_grad(uv, gx, gy);
		vec3 surf;
		if (globe) {
			surf = sample_smooth(globe_tex, uv, gx, gy).rgb;
		} else {
			surf = sample_smooth(day_tex, uv, gx, gy).rgb;
		}
		// Ayrinti: iki olcekte ayni gurultu (seridin en/boy orani 16:3).
		vec2 dq = vec2(96.0, 18.0);
		float n1 = textureGrad(detail_tex, uv * dq, gx * dq, gy * dq).r;
		float n2 = textureGrad(detail_tex, uv * dq * 5.0, gx * dq * 5.0, gy * dq * 5.0).r;
		float nd = n1 * 0.6 + n2 * 0.4 - 0.5;

		float ndl = dot(N, L);
		// Yumusak terminator: atmosfer isigi gece tarafina biraz tasir.
		// Gunes artik gokte doner: golgedeyken de ufukta gunesli Dunya gorunur
		// (pozlama dusuk).
		float ex = mix(0.35, 1.0, daylight);
		float lit = smoothstep(-0.06, 0.22, ndl) * ex;
		float dif = max(ndl, 0.0) * 0.85 + 0.15 * smoothstep(-0.06, 0.3, ndl);
		dif *= ex;
		// Deniz: mavisi baskin; yalniz orada gunes yansimasi.
		float water = clamp((surf.b - max(surf.r, surf.g)) * 14.0, 0.0, 1.0);
		surf *= 1.0 + nd * mix(0.45, 0.12, water);
		vec3 V = -d;
		float cl = 0.0;
		float lights = 0.0;
		if (use_layers && !globe) {
			cl = sample_smooth(cloud_tex, uv + vec2(cloud_drift, 0.0), gx, gy).r;
			// Kenarlar asinir: gurultu en cok yari saydam bolgeyi etkiler.
			cl += nd * 0.9 * cl * (1.0 - cl) * 2.0;
			cl = smoothstep(0.04, 0.62, cl);
			lights = sample_smooth(night_tex, uv, gx, gy).r;
			lights = smoothstep(0.12, 0.85, lights);
		}
		float sp = pow(max(dot(N, normalize(L + V)), 0.0), 120.0) * 0.8 * water * (1.0 - cl) * ex;
		col = surf * dif * 1.9 + sp * vec3(1.0, 0.92, 0.8);
		col = mix(col, vec3(0.95) * (dif * 1.15 + 0.004), cl * 0.92);
		// Gece tarafinda sehir isiklari; bulut altinda sonuk.
		col += vec3(1.0, 0.68, 0.32) * lights * (1.0 - lit) * (1.0 - cl * 0.75) * 0.55;
		// Ince mavi atmosfer: kenara dogru kalinlasir, terminatorde kizillasir.
		float mu = max(dot(N, V), 0.0);
		float hz = pow(1.0 - mu, 2.6);
		vec3 air = mix(vec3(0.55, 0.32, 0.2), vec3(0.3, 0.52, 1.0), smoothstep(-0.05, 0.25, ndl));
		col += vec3(0.015, 0.035, 0.08) * dif;
		col = mix(col, air * (lit * 0.9 + 0.02 * day), clamp(hz * 0.75 + 0.07, 0.0, 1.0));
	} else {
		// --- Uzay: yildiz haritasi + ufukta atmosfer halkasi.
		vec3 ds = star_turn * d;
		vec3 st = star_sky(star_tex, ds, star_low);
		// Yildizlar her yerde (yorunge, asteroit, yoldaki gemi; gunes ya da
		// golge) ayni parlaklikta; yalniz gunesin cevresi parlamada kaybolur.
		float gain = 0.85 * (1.0 - 0.9 * daylight * smoothstep(0.9, 1.0, dot(d, L)));
		col = st * gain;
		float hgt = (b > 0.0) ? closest - R : length(C) - R;
		float g = exp(-max(hgt, 0.0) / 16.0) * 0.9 + exp(-max(hgt, 0.0) / 4.0) * 0.6;
		vec3 limb = mix(vec3(0.25, 0.5, 1.0), vec3(0.7, 0.85, 1.0), exp(-max(hgt, 0.0) / 5.0));
		col = mix(col, vec3(0.0), clamp(g, 0.0, 1.0) * 0.6);
		col += limb * g * (0.15 + 0.85 * day) * 0.8;
		// Gunes diski: Dunya'nin arkasina batar.
		float sd0 = max(dot(d, L), 0.0);
		col += vec3(1.0, 0.97, 0.9) * pow(sd0, 1600.0) * 40.0 * daylight;
		// Ay: kucuk kure, gercek gunes yonuyle aydinlanir (evre kendiliginden).
		if (moon_on && dot(d, moon_dir) > cos(moon_r)) {
			vec3 up = abs(moon_dir.z) < 0.95 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
			vec3 t1 = normalize(cross(moon_dir, up));
			vec3 t2 = cross(t1, moon_dir);
			float sr = sin(moon_r);
			float mx = dot(d, t1) / sr, my = dot(d, t2) / sr;
			float rr = mx * mx + my * my;
			if (rr < 1.0) {
				float mz = sqrt(1.0 - rr);
				vec3 n = mx * t1 + my * t2 - mz * moon_dir;
				vec2 muv = vec2(atan(mx, mz) / TAU + 0.5, 0.5 - asin(clamp(my, -1.0, 1.0)) / PI);
				vec3 alb = use_layers ? texture(moon_tex, muv).rgb * 1.25 : vec3(0.5);
				vec3 mcol = alb * (max(dot(n, L), 0.0) * 1.15 + 0.012);
				col = mix(col, mcol, smoothstep(1.0, 0.9, rr));
			}
		}
	}

	// Gunes parlamasi — golgede gorunmez.
	float sd = max(dot(d, L), 0.0);
	col += vec3(1.0, 0.97, 0.9) * pow(sd, 60.0) * 0.06 * daylight;

	ALBEDO = col;
}
