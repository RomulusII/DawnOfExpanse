// Yildiz haritasi (stars.png) kuzey kutbundan star_low enlemine (-22,5 derece)
// kadar iner. Daha guneyi icin harita 180 derece cevrilip (x ekseni etrafinda)
// ve boylamca kaydirilip okunur: guney kutbunda tekillik/girdap olmaz; sinirda
// 8 derecelik gecis dikisi gizler. (Gercek guney gogu degil, benzer yildiz alani.)
// d: harita cercevesinde birim yon (+y gok kuzeyi).
vec3 star_sky(sampler2D tex, vec3 d, float low) {
	float span = 1.5707963 - low;
	float slat = asin(clamp(d.y, -1.0, 1.0));
	float k = smoothstep(low + 0.14, low, slat);
	vec3 col = vec3(0.0);
	if (k < 1.0) {
		vec2 uv = vec2(atan(d.x, -d.z) / 6.2831853 + 0.5, clamp((1.5707963 - slat) / span, 0.0, 1.0));
		col = texture(tex, uv).rgb * (1.0 - k);
	}
	if (k > 0.0) {
		vec2 uv = vec2(atan(d.x, d.z) / 6.2831853 + 0.87, clamp((1.5707963 + slat) / span, 0.0, 1.0));
		col += texture(tex, uv).rgb * k;
	}
	return col;
}
