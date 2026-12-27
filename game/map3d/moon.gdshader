// Haritadaki Ay kuresi. Yerel cerceve: +z Dunya'ya bakan yuz (boylam 0), +y
// kuzey. Renk NASA LRO (LROC) mozaigi, kabartma LOLA yukseklik haritasi. Isik
// Lommel-Seeliger (dolunayda kenarlar kararmaz); karanlik yuzde Dunya'nin
// yansittigi soluk isik.

shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform sampler2D color_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D height_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform bool use_tex = false;                // uzaktan duz gri: dokular Ay buyuyunce yuklenir
uniform vec3 light_dir = vec3(1.0, 0.0, 0.0);   // yerel cercevede Gunes yonu
uniform float relief = 2.5;                  // kabartma abartisi
uniform float earthshine = 0.03;
uniform float earth_tint : hint_range(0.0, 1.0) = 0.0;   // Dunya'dan gorunum: sari gunes isigi
uniform float detail = 0.0;                  // yakinda ince kabartma

// Yukseklik haritasi 19,4 km'lik araligi 0..1'e sikistirir; bir doku pikseli
// ekvatorda ~7,6 km: egim = fark * 19,4 / 7,6.
const float SLOPE = 2.55;

varying vec3 p_obj;
varying vec3 cam_obj;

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
		// Aynali doseme (kenarlar birlesir); kutuplarin yatay cizgili satirlari alinmaz.
		duv.y = 0.2 + 0.6 * abs(fract(duv.y * 0.5) * 2.0 - 1.0);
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
	float lit = min(2.0 * mu0 / (mu0 + mu), 1.1) * geo;
	// Dunya'dan gorunumde atmosferden gecen isik: hafif sari.
	vec3 sun_col = mix(vec3(1.0), vec3(1.0, 0.92, 0.72), earth_tint);
	return albedo * (lit * 1.05 * sun_col + earthshine * vec3(0.8, 0.9, 1.1));
}

void vertex() {
	p_obj = VERTEX;
	cam_obj = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(p_obj);
	vec3 D = normalize(p_obj - cam_obj);
	if (use_tex) {
		ALBEDO = moon_color(n, D, light_dir);
	} else {
		ALBEDO = vec3(0.6) * (smoothstep(-0.05, 0.5, dot(n, light_dir)) + 0.12);
	}
}
