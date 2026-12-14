shader_type canvas_item;
// Ship loading screen: night sea and sky behind the ship, all on the GPU.
// The rect is the rising "curtain": its top edge is a moving wave, the horizon sits at `horizon` px from the top.
//   * sky: deep blue to teal at the horizon, twinkling stars, a moon with a halo
//   * sea: layered moving swells, a glittering moon path, foam crests, darker with depth

uniform float t = 0.0;
uniform vec2 rect_size = vec2(960.0, 540.0);
uniform float horizon = 276.0;       // px from the rect top
uniform float edge = 14.0;           // height of the wavy top edge, px
uniform float moon_x = 0.78;         // 0..1 across the rect

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 px = UV * rect_size;
	// wavy curtain edge
	float wave_top = edge * 0.5 + sin(px.x * 0.03 + t * 3.0) * 5.0 + sin(px.x * 0.071 - t * 2.1) * 2.5;
	float a = smoothstep(wave_top - 1.5, wave_top + 1.5, px.y);
	vec3 col;
	float hz = horizon;
	if (px.y < hz) {
		// sky
		float k = clamp(px.y / hz, 0.0, 1.0);
		col = mix(vec3(0.03, 0.09, 0.18), vec3(0.10, 0.30, 0.42), k * k);
		// stars, twinkling
		vec2 cell = floor(px / 9.0);
		float st = step(0.985, hash(cell));
		float tw = 0.55 + 0.45 * sin(t * (2.0 + hash(cell + 3.0) * 4.0) + hash(cell) * 30.0);
		vec2 sp = fract(px / 9.0) - 0.5;
		col += vec3(0.9, 0.95, 1.0) * st * tw * smoothstep(0.22, 0.0, length(sp)) * (1.0 - k);
		// moon and halo
		vec2 mp = vec2(moon_x * rect_size.x, hz * 0.36);
		float md = length(px - mp);
		col += vec3(1.0, 0.95, 0.8) * smoothstep(19.0, 17.0, md);
		col += vec3(0.45, 0.55, 0.65) * 0.35 * exp(-md / 60.0);
		// a thin glow line on the horizon
		col += vec3(0.3, 0.5, 0.6) * 0.25 * exp(-(hz - px.y) / 6.0);
	} else {
		// sea
		float d = (px.y - hz) / max(1.0, rect_size.y - hz);       // 0 at the horizon, 1 at the bottom
		float persp = 1.0 / (0.08 + d * 1.6);                      // waves get bigger towards the viewer
		vec2 q = vec2(px.x * 0.012 * persp * 0.25, (px.y - hz) * 0.05);
		float w = sin(q.x * 3.1 + t * 1.4 + q.y * 2.0) * 0.5
			+ sin(q.x * 5.3 - t * 1.9 + q.y * 3.3) * 0.3
			+ (noise(vec2(px.x * 0.02, px.y * 0.08) + vec2(t * 0.35, -t * 0.2)) - 0.5) * 0.7;
		col = mix(vec3(0.10, 0.30, 0.45), vec3(0.02, 0.08, 0.16), clamp(d * 1.3, 0.0, 1.0));
		col += vec3(0.05, 0.12, 0.16) * w;
		// moon path: glitter that dances on the wave tops
		float mx = moon_x * rect_size.x;
		float path = exp(-pow((px.x - mx) / (40.0 + d * 160.0), 2.0));
		float glit = step(0.82, noise(vec2(px.x * 0.09, px.y * 0.35) + vec2(t * 0.8, t * 1.7)));
		col += vec3(1.0, 0.95, 0.8) * path * (0.12 + glit * 0.75) * (1.0 - d * 0.4);
		// foam crests
		float crest = smoothstep(0.62, 0.8, w) * (0.25 + d * 0.5);
		col = mix(col, vec3(0.78, 0.9, 0.95), crest * 0.35);
		// horizon haze
		col = mix(col, vec3(0.10, 0.30, 0.42), exp(-(px.y - hz) / 5.0) * 0.8);
	}
	COLOR = vec4(col, a);
}
