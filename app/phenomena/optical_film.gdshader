shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
#include "res://rendering/optical/spectral_math.gdshaderinc"
#include "res://phenomena/nodal_grid.gdshaderinc"
// Artistic RGB-band film; bounded history changes actual thickness and shape.
uniform sampler2D history_map : filter_linear, repeat_disable;
uniform sampler2D field_map : filter_linear, repeat_disable;
uniform int form = 0;
uniform float phase_time = 0.0;
uniform float tension = 0.5;
uniform float storm = 0.3;
uniform float growth = 0.4;
uniform float excitation = 0.0;
uniform float temperature = 0.5;
uniform float optical_gain = 0.6;
uniform float coupling = 0.6;
uniform float opacity = 0.34;
uniform float span = 1.0;
uniform vec3 tint : source_color = vec3(0.25, 0.78, 0.95);
instance uniform float layer_index = 0.0;
varying vec3 world_position;
varying vec3 local_position;
varying vec2 film_uv;
varying float deposited;
varying float stress;

vec3 film_position(vec2 uv) {
	vec2 q = (uv - vec2(0.5)) * vec2(12.0, 7.0);
	float slow = phase_time * 0.16;
	float fold = 0.0;
	if (form == 0) {
		float a = uv.x * TAU;
		float radius = (0.30 + sqrt(max(uv.y, 0.001)) * 3.15) * (1.0 + 0.12 * sin(a * 5.0 + slow));
		q = vec2(cos(a), sin(a) * 0.78) * radius;
		fold = sin(a * 5.0 + slow) * uv.y * (0.2 + tension * 0.65);
	}
	vec2 state_uv = xeno_nodal_grid_uv(q * span / vec2(14.0, 9.0) + vec2(0.5), textureSize(history_map, 0));
	float pressure = texture(field_map, state_uv).b * coupling;
	float history = texture(history_map, state_uv).r;
	if (form == 0) {
		return vec3(q, (1.0 - uv.y) * 1.7 + fold + pressure * storm * 0.8
			+ history * coupling * 0.5 + layer_index * 0.24) * span;
	}
	if (form == 2) {
		float radius = length(q);
		float angle = radius > 0.0001 ? atan(q.y, q.x) : 0.0;
		float defect = sin(radius * 2.2 - slow * 2.0 + angle * 2.0);
		return vec3(q, defect * (0.22 + tension * 0.75) + pressure * storm
			+ history * 0.55 + layer_index * 0.27) * span;
	}
	float ridge = sin(q.x * 0.58 + slow) * cos(q.y * 0.73 - slow * 0.61);
	float wave = sin(q.x * 1.7 + q.y * 0.9 - phase_time * 0.45) * 0.13;
	return vec3(q, ridge * (0.45 + tension * 0.9) + wave * storm + pressure * 0.7
		+ history * 0.6 + layer_index * 0.31) * span;
}
void vertex() {
	film_uv = UV;
	vec3 p = film_position(UV);
	float eps = 0.002;
	vec3 du = film_position(UV + vec2(eps, 0.0)) - film_position(UV - vec2(eps, 0.0));
	vec3 dv = film_position(UV + vec2(0.0, eps)) - film_position(UV - vec2(0.0, eps));
	NORMAL = normalize(cross(du, dv) + vec3(0.0, 0.0, 0.00001));
	VERTEX = p;
	local_position = p;
	world_position = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec2 state_uv = xeno_nodal_grid_uv(p.xy / vec2(14.0, 9.0) + vec2(0.5), textureSize(history_map, 0));
	deposited = texture(history_map, state_uv).r;
	stress = texture(field_map, state_uv).b * coupling;
}
void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize(CAMERA_POSITION_WORLD - world_position);
	if (dot(n, v) < 0.0) { n = -n; }
	float facing = abs(dot(n, v));
	float ior_value = 1.05 + optical_gain * 0.7;
	float eta = 1.0 / ior_value;
	float in_film = sqrt(max(0.001, 1.0 - eta * eta * (1.0 - facing * facing)));
	float thickness = clamp(0.12 + temperature * 0.32 + deposited * coupling * 0.65
		+ (stress * 0.1 + 0.07 * sin(film_uv.x * 12.0 + film_uv.y * 7.0 + phase_time * 0.17)) * tension, 0.04, 1.5);
	vec3 bands = xeno_film_response(thickness, in_film, layer_index * 0.55, ior_value, optical_gain * 0.75, 0.32);
	float r0 = pow((ior_value - 1.0) / (ior_value + 1.0), 2.0);
	float fresnel = r0 + (1.0 - r0) * pow(1.0 - facing, 5.0);
	vec3 attenuation = exp(-(vec3(1.0) - tint * 0.72) * thickness / max(in_film, 0.14));
	vec3 light = xeno_optical_illumination(reflect(-v, n), local_position, 0.4, phase_time * 0.31, 1.8, 0.65);
	// Snell direction samples the same analytical lighting environment. This
	// does not sample/refract other transparent objects or the screen buffer.
	vec3 transmitted = xeno_optical_illumination(refract(-v, n, eta), local_position,
		-0.3, phase_time * 0.19, 0.9, 0.4) * attenuation * (1.0 - fresnel);
	float fibre = pow(0.5 + 0.5 * sin(film_uv.y * 480.0 + stress * 6.0), 18.0);
	vec3 colour = mix(tint * 0.62, bands * 0.9 + tint * 0.2, optical_gain) * attenuation;
	colour += light * (0.18 + fresnel * 1.5) + transmitted * 0.22
		+ tint * (fibre * 0.26 + pow(1.0 - facing, 2.0) * 0.3 + excitation * 0.5);
	float edge = smoothstep(0.0, 0.025, film_uv.y) * (1.0 - smoothstep(0.96, 1.0, film_uv.y));
	if (form != 0) { edge *= smoothstep(0.0, 0.035, film_uv.x) * (1.0 - smoothstep(0.965, 1.0, film_uv.x)); }
	float pores = 1.0;
	if (form == 1) {
		float cellular = sin(film_uv.x * 53.0 + stress * 3.0) * sin(film_uv.y * 37.0 - stress * 2.0);
		pores = smoothstep(-0.38 - growth * 0.25, -0.16 - growth * 0.25, cellular + deposited * 0.25);
	} else if (form == 2) {
		float radius = length((film_uv - vec2(0.5)) * vec2(12.0, 7.0));
		float angular = radius > 0.0001 ? atan(film_uv.y - 0.5, film_uv.x - 0.5) : 0.0;
		pores = 0.12 + pow(0.5 + 0.5 * sin(radius * 6.0 - phase_time * 0.45 + angular * 2.0), 5.0) * 0.88;
	}
	ALBEDO = colour;
	ALPHA = clamp(opacity * (0.45 + fresnel * 0.8 + fibre * 0.18 + deposited * 0.18) * edge * pores, 0.0, 0.72);
}
