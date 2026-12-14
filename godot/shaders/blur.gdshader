shader_type canvas_item;
// Impact smear: radial zoom blur of the whole frame from the hit point.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec2 center = vec2(0.5);
uniform float strength = 0.0;

void fragment() {
	vec2 dir = SCREEN_UV - center;
	vec4 acc = vec4(0.0);
	for (int i = 0; i < 6; i++) {
		float s = 1.0 - strength * float(i) / 6.0;
		acc += texture(screen_tex, center + dir * s);
	}
	COLOR = acc / 6.0;
}
