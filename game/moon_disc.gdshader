// Haritada buyutulen Ay (docs/uzay-kaynaklari.md): Dunya'dan gorunen yakin
// yuz, oyun tarihindeki evreyle aydinlanir. Renk NASA LRO (LROC) mozaigi,
// kabartma LOLA yukseklik haritasi (terminator boyunca krater golgeleri).
// Isik Lommel-Seeliger: dolunayda Ay'in kenarlari kararmaz (gercekte de oyle).
// Karanlik yuzde Dunya'nin yansittigi soluk isik (dunya isigi).

shader_type canvas_item;

uniform sampler2D color_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D height_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 light_dir = vec3(1.0, 0.0, 0.0);   // gorus uzayi: x sag, y yukari, z bakana dogru
uniform float disk = 0.8;          // diskin yaricapi (dortgenin yari boyuna oran)
uniform float relief = 2.5;        // kabartma abartisi
uniform float earthshine = 0.03;   // karanlik yuzun soluk isigi
uniform float reveal : hint_range(0.0, 1.0) = 1.0;   // acilis gecisi
uniform float view_lon = 0.0;     // Ay'in cevresinde donus: ortadaki boylam (radyan)

// Yukseklik haritasi 19,4 km'lik araligi 0..1'e sikistirir; bir doku pikseli
// ekvatorda ~7,6 km: egim = fark * 19,4 / 7,6.
const float SLOPE = 2.55;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) / disk;
	p.y = -p.y;
	float r = length(p);
	float aa = fwidth(r) * 1.5;
	// Diskin cevresinde haritayi bastiran yumusak karanlik hale.
	float halo = 0.62 * (1.0 - smoothstep(1.0, 1.0 / disk, r));
	if (r > 1.0 + aa) {
		COLOR = vec4(0.0, 0.0, 0.0, halo * reveal);
	} else {
		vec3 n = vec3(p, sqrt(max(1.0 - r * r, 0.0)));
		float lon = atan(n.x, n.z);
		float lat = asin(clamp(n.y, -1.0, 1.0));
		// Doku boylami donusle kayar; yuzey cercevesi (east/north) gorus uzayinda kalir.
		vec2 uv = vec2((lon + view_lon) / TAU + 0.5, 0.5 - lat / PI);
		vec3 albedo = texture(color_tex, uv).rgb;

		vec2 ts = 1.0 / vec2(textureSize(height_tex, 0));
		float h0 = texture(height_tex, uv).r;
		float he = texture(height_tex, uv + vec2(ts.x, 0.0)).r;
		float hn = texture(height_tex, uv - vec2(0.0, ts.y)).r;
		vec3 east = vec3(cos(lon), 0.0, -sin(lon));
		vec3 north = vec3(-sin(lat) * sin(lon), cos(lat), -sin(lat) * cos(lon));
		float ge = (he - h0) * SLOPE * relief / max(cos(lat), 0.2);
		float gn = (hn - h0) * SLOPE * relief;
		vec3 nn = normalize(n - east * ge - north * gn);

		vec3 L = normalize(light_dir);
		float mu0 = max(dot(nn, L), 0.0);
		// Kabartma terminatoru kaydirmasin: geometrik isik sinirinda yumusak gecis.
		float geo = smoothstep(-0.04, 0.06, dot(n, L));
		float mu = max(n.z, 0.05);
		float lit = 2.0 * mu0 / (mu0 + mu) * geo;
		vec3 col = albedo * (lit * 1.05 + earthshine * vec3(0.8, 0.9, 1.1));
		float edge = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
		col = mix(vec3(0.0), col, edge);
		COLOR = vec4(col, max(edge, halo) * reveal);
	}
}
