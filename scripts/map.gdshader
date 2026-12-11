shader_type canvas_item;
render_mode unshaded;

// Region id per map cell, packed into R (low byte) and G (high byte).
uniform sampler2D region_tex : filter_nearest;
// Row 0: colour of the realm owning each region. Row 1: owner id + 1 (0 = sea / nobody).
uniform sampler2D realm_tex : filter_nearest;
uniform vec2 grid = vec2(320.0, 180.0);
uniform vec2 art = vec2(640.0, 360.0);
uniform int selected = -1;
uniform int hovered = -1;
uniform float tint = 0.36;

int region_at(vec2 uv) {
	ivec2 c = ivec2(clamp(floor(uv * grid), vec2(0.0), grid - 1.0));
	vec4 v = texelFetch(region_tex, c, 0);
	return int(v.r * 255.0 + 0.5) + int(v.g * 255.0 + 0.5) * 256;
}

int owner_of(int rid) {
	vec4 v = texelFetch(realm_tex, ivec2(rid, 1), 0);
	return int(v.r * 255.0 + 0.5) + int(v.g * 255.0 + 0.5) * 256 - 1;
}

void fragment() {
	vec3 col = texture(TEXTURE, UV).rgb;
	vec2 pix = floor(UV * art);
	vec2 uv = (pix + 0.5) / art;
	vec2 px = 1.0 / art;
	int rid = region_at(uv);
	int own = owner_of(rid);

	if (own >= 0) {
		vec3 rc = texelFetch(realm_tex, ivec2(rid, 0), 0).rgb;
		float t = tint + (own == selected ? 0.1 : 0.0);
		col = mix(col, rc, t);

		int n1 = region_at(uv + vec2(px.x, 0.0));
		int n2 = region_at(uv - vec2(px.x, 0.0));
		int n3 = region_at(uv + vec2(0.0, px.y));
		int n4 = region_at(uv - vec2(0.0, px.y));
		bool outer = (owner_of(n1) != own) || (owner_of(n2) != own) || (owner_of(n3) != own) || (owner_of(n4) != own);
		bool inner_line = (n1 != rid) || (n2 != rid) || (n3 != rid) || (n4 != rid);
		bool band = false;
		if (!outer) {
			int m1 = owner_of(region_at(uv + vec2(2.0 * px.x, 0.0)));
			int m2 = owner_of(region_at(uv - vec2(2.0 * px.x, 0.0)));
			int m3 = owner_of(region_at(uv + vec2(0.0, 2.0 * px.y)));
			int m4 = owner_of(region_at(uv - vec2(0.0, 2.0 * px.y)));
			band = (m1 != own) || (m2 != own) || (m3 != own) || (m4 != own);
		}

		if (outer) {
			col = rc * 0.38;
		} else if (band) {
			col = mix(col, rc * 1.15, 0.7);
		} else if (inner_line && mod(pix.x + pix.y, 2.0) < 1.0) {
			col *= 0.82;
		}
		if (own == selected && (outer || band)) {
			col = mix(col, vec3(1.0, 0.86, 0.35), 0.55 + 0.25 * sin(TIME * 4.0));
		}
		if (rid == hovered) {
			col = mix(col, vec3(1.0, 0.97, 0.85), 0.2);
		}
	}

	// Soft vignette for an old-map feel.
	vec2 q = (UV - 0.5) * vec2(1.0, 0.9);
	float vig = 1.0 - 0.45 * pow(length(q) * 1.35, 3.0);
	col *= clamp(vig, 0.55, 1.0);
	COLOR = vec4(col, 1.0);
}
