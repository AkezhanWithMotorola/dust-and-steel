shader_type canvas_item;
render_mode unshaded;
uniform float reveal = 1.0;
uniform float fade = 1.0;

float grain(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .11369, .13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float wash(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(i), grain(i+vec2(1.,0.)), f.x),
		mix(grain(i+vec2(0.,1.)), grain(i+vec2(1.)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * vec2(960., 540.);
	float dust = grain(floor(p));
	float radius = length((UV - .5) * vec2(1.26, 1.));
	float value = .935 - .38 * smoothstep(.29, .93, radius)
		+ .032 * (dust - .5) + .018 * (wash(p*.044) - .5);
	float fibre = wash(p * vec2(.005,.51)) * .15 + wash(p * vec2(.003,.08)) * .23;
	float bow = .085 * sin(UV.y * 9. + UV.x * 3.) + .07 * sin(UV.y * 15.);
	float tip = 1.8 * reveal - .63 + fibre + bow - UV.x;
	float pigment = smoothstep(-.085, .16, tip + .022 * dust);
	COLOR = vec4(vec3(value * pigment) * vec3(1.,.998,.993), fade);
}
