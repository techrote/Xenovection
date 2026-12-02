shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;

// A persistent instanced ribbon. Projection uses the qualified filament
// quotient-derivative contract, preserving subpixel coverage at oblique angles.
uniform float life_time = 0.0;
uniform float storm = 0.3;
uniform float flow = 0.7;
uniform float temperature = 0.45;
uniform float line_width = 0.72;
uniform int mode = 0;
varying vec4 living_state;
varying float half_extent;

void vertex() {
	living_state = INSTANCE_CUSTOM;
	float t = UV.x;
	float e = 4.0 * t * (1.0 - t);
	float ed = 4.0 - 8.0 * t;
	float phase = life_time * (0.42 + flow * 0.35) + living_state.r * TAU;
	float w = 0.035 + storm * 0.055;
	vec2 sway = w * vec2(sin(phase + t * 3.2), cos(phase * 0.73 + t * 4.1));
	vec2 derivative = w * vec2(3.2 * cos(phase + t * 3.2), -4.1 * sin(phase * 0.73 + t * 4.1));
	vec3 point = vec3(e * sway.x, t, e * sway.y);
	vec3 tangent = vec3(ed * sway.x + e * derivative.x, 1.0, ed * sway.y + e * derivative.y);
	vec4 view_p = MODELVIEW_MATRIX * vec4(point, 1.0);
	vec4 view_t = MODELVIEW_MATRIX * vec4(tangent, 0.0);
	vec4 clip = PROJECTION_MATRIX * view_p;
	vec4 clip_t = PROJECTION_MATRIX * view_t;
	vec2 derivative_px = (clip_t.xy * clip.w - clip.xy * clip_t.w) * VIEWPORT_SIZE;
	float tangent_length = length(derivative_px);
	vec2 side = tangent_length > 0.00001 ? vec2(-derivative_px.y, derivative_px.x) / tangent_length : vec2(1.0, 0.0);
	float width = line_width * (0.65 + living_state.g * 0.6 + living_state.b * 0.65);
	half_extent = width * 0.5 + 0.75;
	clip.xy += side * (UV.y * 2.0 - 1.0) * half_extent * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
	VERTEX = point;
}

void fragment() {
	float width = line_width * (0.65 + living_state.g * 0.6 + living_state.b * 0.65);
	float coverage = clamp(width * 0.5 + 0.5 - abs(UV.y * 2.0 - 1.0) * half_extent, 0.0, min(width, 1.0));
	vec3 cool = vec3(0.16, 0.75, 0.72);
	vec3 warm = vec3(0.95, 0.38, 0.18);
	if (mode == 1) { cool = vec3(0.36, 0.56, 0.98); warm = vec3(0.98, 0.36, 0.70); }
	if (mode == 2) { cool = vec3(0.16, 0.43, 0.56); warm = vec3(1.0, 0.83, 0.37); }
	if (mode == 3) { cool = vec3(0.25, 0.75, 0.43); warm = vec3(0.83, 0.39, 0.89); }
	float phase = living_state.r * 0.65 + temperature * 0.35;
	vec3 pigment = mix(cool, warm, phase);
	float pulse = pow(0.5 + 0.5 * cos(TAU * (UV.x * 0.9 - life_time * 0.3 + living_state.a)), 10.0);
	pigment = mix(pigment, vec3(0.86, 0.97, 1.0), living_state.b * 0.85 + pulse * 0.13);
	ALBEDO = pigment * (0.7 + living_state.g * 0.7 + living_state.b * 2.2);
	ALPHA = coverage * (0.44 + living_state.g * 0.35) * (0.75 + pulse * 0.25);
}
