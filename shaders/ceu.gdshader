shader_type sky;
// Céu de noite no sítio: degradê até o horizonte, estrelas, lua com halo e nuvens finas
// passando na frente dela. Poucas cores, para casar com o resto (PS1).

uniform sampler2D lua : source_color, filter_nearest;
uniform vec3 lua_dir = vec3(-0.35, 0.42, -0.84);

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(vec3(0.021, 0.027, 0.042), vec3(0.006, 0.008, 0.018), pow(up, 0.5));
	// Estrelas: uma por célula de uma grade em coordenadas esféricas.
	vec2 g = vec2(atan(d.x, d.z) * 70.0, d.y * 90.0);
	float s = h(floor(g));
	float tw = 0.7 + 0.3 * sin(TIME * 1.5 + s * 90.0);
	if (s > 0.985 && d.y > 0.05 && length(fract(g) - 0.5) < 0.16) {
		c += vec3(0.30, 0.32, 0.38) * tw * (s - 0.985) / 0.015;
	}
	// Lua.
	vec3 l = normalize(lua_dir);
	vec3 r = normalize(cross(vec3(0, 1, 0), l));
	vec3 u = cross(l, r);
	vec2 q = vec2(dot(d, r), dot(d, u)) / 0.34;
	if (dot(d, l) > 0.0 && max(abs(q.x), abs(q.y)) < 0.5) {
		vec4 m = texture(lua, q + 0.5);
		c = mix(c, m.rgb * mix(0.25, 0.9, step(0.95, m.a)), m.a);
	}
	// Nuvens finas.
	if (d.y > 0.02) {
		vec2 p = d.xz / (d.y + 0.18) * 1.6 + vec2(TIME * 0.006, 0.0);
		float n = vn(p) * 0.55 + vn(p * 2.3) * 0.3 + vn(p * 5.1) * 0.15;
		n = smoothstep(0.48, 0.74, n) * smoothstep(0.02, 0.2, d.y);
		float near = pow(max(dot(d, l), 0.0), 24.0);
		c = mix(c, vec3(0.016, 0.019, 0.028) + vec3(0.13, 0.14, 0.17) * near, floor(n * 5.0 + 0.5) / 5.0 * 0.85);
	}
	COLOR = c;
}
