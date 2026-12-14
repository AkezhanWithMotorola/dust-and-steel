shader_type canvas_item;
// Lighting for the fighter layer (replaces the old thick ink contour).
// The layer is rendered into a transparent SubViewport; edges are found from the alpha
// gradient, so every silhouette gets:
//   * a rim light on the side facing the sun / moon (colour and strength per time of day),
//   * a soft shaded edge on the far side instead of a hard outline,
//   * warm light from the campfire at night,
//   * an ambient tint (cool and dim at night, warm at sunset).

uniform vec3 ambient = vec3(1.0);
uniform vec3 rim_color = vec3(1.0, 0.95, 0.8);
uniform float rim_strength = 0.6;
uniform vec2 light_dir = vec2(0.4, -0.9);   // towards the light, screen space (y down)
uniform vec3 shade_color = vec3(0.4, 0.3, 0.3);
uniform float edge_px = 3.0;                // edge width in texture pixels
uniform vec2 fire_uv = vec2(0.12, 0.81);
uniform vec3 fire_color = vec3(1.0, 0.62, 0.28);
uniform float fire_strength = 0.0;
uniform float aspect = 1.7778;
// the arena-object layer uses the same light, plus a fade, a dim and a slow sheen sweeping across the objects
uniform float layer_alpha = 1.0;
uniform float layer_dim = 0.0;
uniform float sheen = 0.0;
uniform float sheen_t = 0.0;

#define A_AT(uv) texture(TEXTURE, uv).a

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a < 0.003) {
		COLOR = vec4(0.0);
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE * edge_px;
		vec2 ld = normalize(light_dir * vec2(1.0, aspect));
		float rim = 1.0 - 0.5 * (A_AT(UV + ld * px) + A_AT(UV + ld * px * 2.0));
		float shadow = 1.0 - 0.5 * (A_AT(UV - ld * px) + A_AT(UV - ld * px * 2.0));
		vec2 q = TEXTURE_PIXEL_SIZE * edge_px * 0.6;
		float around = A_AT(UV + vec2(q.x, 0.0)) + A_AT(UV - vec2(q.x, 0.0))
			+ A_AT(UV + vec2(0.0, q.y)) + A_AT(UV - vec2(0.0, q.y));
		float edge = clamp(1.0 - around * 0.25, 0.0, 1.0);
		rim = clamp(rim, 0.0, 1.0);
		shadow = clamp(shadow, 0.0, 1.0);

		vec3 base = c.rgb * ambient;
		// body shading: the side turned away from the light is darker and tinted
		base = mix(base, base * shade_color * 1.7, shadow * 0.5);
		// soft contour that follows the light instead of an ink outline
		base = mix(base, shade_color * 0.45, edge * 0.5 * (1.0 - rim));
		base += rim_color * rim * rim_strength * 0.75;

		// campfire point light (warm), with its own small rim
		vec2 to_f = (fire_uv - UV) * vec2(aspect, 1.0);
		float fd = length(to_f);
		float fk = fire_strength * smoothstep(0.75, 0.0, fd);
		float frim = 1.0 - A_AT(UV + normalize(to_f + vec2(0.0001)) * vec2(1.0 / aspect, 1.0) * px * 1.5);
		base += c.rgb * fire_color * fk * 0.55 + fire_color * clamp(frim, 0.0, 1.0) * fk * 0.7;

		// sheen: a soft diagonal band of light that sweeps across the layer every few seconds
		float sw = UV.x * aspect * 0.55 + UV.y * 0.8 - (fract(sheen_t * 0.2) * 3.4 - 0.7);
		float band = exp(-sw * sw * 140.0);
		base += vec3(1.0, 0.97, 0.88) * band * sheen * (0.22 + rim * 0.45);
		base *= 1.0 - layer_dim;
		COLOR = vec4(base, c.a * layer_alpha);
	}
}
