// Haritada Ay odagi (docs/uzay-kaynaklari.md): kucuk bir isin izleyici.
// Ay merkezde, yaricap 1; Ay'a sabit cerceve: +z Dunya'ya bakan yuz (boylam
// 0), +y kuzey. Kamera Ay'in cevresinde doner, yorunge yonune yuvarlanir ve
// ufka egilir (map_view.gd _layout_moon). Renk NASA LRO (LROC) mozaigi,
// kabartma LOLA yukseklik haritasi. Isik Lommel-Seeliger (dolunayda kenarlar
// kararmaz); karanlik yuzde Dunya'nin yansittigi soluk isik. Yakin gorunumde
// arka planda yildizlar, gunes ve kucuk Dunya.

shader_type canvas_item;

#include "res://game/base3d/star_sky.gdshaderinc"
uniform sampler2D color_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D height_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D star_tex : source_color, filter_linear, repeat_enable, hint_default_black;
uniform vec3 light_dir = vec3(1.0, 0.0, 0.0);   // Ay cercevesinde gunes yonu
uniform vec3 cam_pos = vec3(0.0, 0.0, 3.0);     // Ay yaricapi biriminde
uniform vec3 cam_right = vec3(1.0, 0.0, 0.0);
uniform vec3 cam_up = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_fwd = vec3(0.0, 0.0, -1.0);
uniform float focal = 800.0;                    // piksel
uniform vec2 center_px = vec2(400.0);           // izdusum merkezi (dortgen icinde, piksel)
uniform vec2 rect_px = vec2(800.0);             // dortgenin boyu (piksel)
uniform float relief = 2.5;        // kabartma abartisi
uniform float earthshine = 0.03;   // karanlik yuzun soluk isigi
uniform float reveal : hint_range(0.0, 1.0) = 1.0;   // acilis gecisi
uniform float space : hint_range(0.0, 1.0) = 0.0;    // 0: harita gorunur (hale), 1: uzay
uniform float star_low = -0.392699;
uniform float earth_tint : hint_range(0.0, 1.0) = 0.0;   // Dunya'dan gorunum: sari gunes isigi
uniform float detail = 0.0;        // yakinda ince kabartma (ayni yukseklik haritasi, sik dosenmis)

// Yukseklik haritasi 19,4 km'lik araligi 0..1'e sikistirir; bir doku pikseli
// ekvatorda ~7,6 km: egim = fark * 19,4 / 7,6.
const float SLOPE = 2.55;
const float EARTH_R = 0.05;        // Dunya'nin gorunen yaricapi (radyan; ~3 kat)

vec3 moon_color(vec3 n, vec3 D, vec3 L) {
	float lon = atan(n.x, n.z);
	float lat = asin(clamp(n.y, -1.0, 1.0));
	vec2 uv = vec2(lon / TAU + 0.5, 0.5 - lat / PI);
	// Mip secimi gercek boya gore: boylam dikisinde sicrama yok, kutba yakin
	// boylam yonundeki sikisma (cos lat) mip'i bulaniklastirmaz.
	float cl = max(cos(lat), 0.002);
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	gx.x = (gx.x - round(gx.x)) * cl;
	gy.x = (gy.x - round(gy.x)) * cl;
	vec3 albedo = textureGrad(color_tex, uv, gx, gy).rgb;
	vec2 ts = 1.0 / vec2(textureSize(height_tex, 0));
	float h0 = textureGrad(height_tex, uv, gx, gy).r;
	// Dogu farki kuzeyle ayni gercek uzaklikta: kutba yakin bir dokunun
	// genisligi cok kisa, 8 bit gurultusu isinsal cizgilere buyurdu.
	float he = textureGrad(height_tex, uv + vec2(ts.y * 0.5 / cl, 0.0), gx, gy).r;
	float hn = textureGrad(height_tex, uv - vec2(0.0, ts.y), gx, gy).r;
	vec3 east = vec3(cos(lon), 0.0, -sin(lon));
	vec3 north = vec3(-sin(lat) * sin(lon), cos(lat), -sin(lat) * cos(lon));
	float ge = (he - h0) * SLOPE * relief;
	float gn = (hn - h0) * SLOPE * relief;
	if (detail > 0.0) {
		// Alcakta doku ~5 km/piksel bulanik kalir: yukseklik haritasi 48 kat
		// sik dosenip ince krater kabartmasi ve parlaklik oynamasi verir.
		vec2 duv = uv * vec2(96.0, 48.0);
		float d0 = texture(height_tex, duv).r;
		float de = texture(height_tex, duv + vec2(ts.x, 0.0)).r;
		float dn = texture(height_tex, duv - vec2(0.0, ts.y)).r;
		ge += (de - d0) * SLOPE * 6.0 * detail;
		gn += (dn - d0) * SLOPE * 6.0 * detail;
		albedo *= 1.0 + (d0 - 0.5) * 0.5 * detail;
	}
	vec3 nn = normalize(n - east * ge - north * gn);
	float mu0 = max(dot(nn, L), 0.0);
	// Kabartma terminatoru kaydirmasin: geometrik isik sinirinda yumusak gecis.
	float geo = smoothstep(-0.04, 0.06, dot(n, L));
	float mu = max(dot(n, -D), 0.05);
	float lit = 2.0 * mu0 / (mu0 + mu) * geo;
	// Dunya'dan gorunumde atmosferden gecen isik: hafif sari.
	vec3 sun_col = mix(vec3(1.0), vec3(1.0, 0.92, 0.72), earth_tint);
	return albedo * (lit * 1.05 * sun_col + earthshine * vec3(0.8, 0.9, 1.1));
}

vec3 sky(vec3 D, vec3 L) {
	vec3 col = vec3(0.0);
	col = star_sky(star_tex, D, star_low);
	col *= 0.85;
	float sd = max(dot(D, L), 0.0);
	col += vec3(1.0, 0.97, 0.9) * (pow(sd, 1600.0) * 40.0 + pow(sd, 60.0) * 0.06);
	// Dunya: Ay'in yakin yuzunun baktigi yonde (+z) kucuk mavi kure.
	vec3 EDIR = vec3(0.0, 0.0, 1.0);
	if (dot(D, EDIR) > cos(EARTH_R)) {
		float sr = sin(EARTH_R);
		float ex = D.x / sr, ey = D.y / sr;
		float rr = ex * ex + ey * ey;
		if (rr < 1.0) {
			vec3 en = vec3(ex, ey, -sqrt(1.0 - rr));
			float l = max(dot(en, L), 0.0);
			float cloud = smoothstep(0.55, 0.9, fract(sin(ey * 9.0 + ex * 3.0) * 4.0));
			vec3 ec = mix(vec3(0.12, 0.3, 0.75), vec3(0.85), cloud);
			col = mix(col, ec * (l * 1.1 + 0.01), smoothstep(1.0, 0.85, rr));
		}
	}
	return col;
}

void fragment() {
	vec2 px = UV * rect_px;
	vec2 s = (px - center_px) / focal;
	s.y = -s.y;
	vec3 D = normalize(cam_right * s.x + cam_up * s.y + cam_fwd);
	vec3 L = normalize(light_dir);
	vec3 P = cam_pos;
	float pp = dot(P, P);
	float b = dot(P, D);
	float m = sqrt(max(pp - b * b, 0.0));       // isinin merkeze en yakin uzakligi
	float w = sqrt(max(pp - 1.0, 1e-4)) / focal * 1.2;
	float cover = b < 0.0 ? 1.0 - smoothstep(1.0 - w, 1.0 + w, m) : 0.0;

	// Arka plan: uzakta haritayi bastiran hale, yakinda uzay.
	float alpha_m = asin(clamp(1.0 / sqrt(pp), 0.0, 1.0));
	float ang = acos(clamp(dot(D, -P / sqrt(pp)), -1.0, 1.0));
	float halo = 0.62 * (1.0 - smoothstep(alpha_m, alpha_m * 1.25, ang));
	vec3 bg = space > 0.0 ? sky(D, L) * space : vec3(0.0);
	float bga = max(space, halo);

	vec3 col = bg;
	if (cover > 0.0) {
		float mm = min(m, 0.9999);
		float t = -b - sqrt(max(1.0 - mm * mm, 0.0));
		vec3 n = normalize(P + D * t);
		col = mix(bg, moon_color(n, D, L), cover);
	}
	COLOR = vec4(col, mix(bga, 1.0, cover) * reveal);
}
