shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
#include "res://phenomena/nodal_grid.gdshaderinc"
// One bounded analytic volume: 16/28/40 samples, front-to-back transmittance,
// opaque-depth clipping. No multi-hit transparent transport or screen copy.
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D history_map : filter_linear, repeat_disable;
uniform sampler2D field_map : filter_linear, repeat_disable;
uniform mat4 world_to_volume;
uniform vec3 extent = vec3(7.0, 4.5, 3.0);
uniform vec3 tint : source_color = vec3(0.28, 0.63, 0.92);
uniform int march_steps = 28;
uniform bool adaptive_sampling = false;
uniform int mode = 0;
uniform float phase_time = 0.0;
uniform float density = 0.38;
uniform float storm = 0.3;
uniform float flow = 0.8;
uniform float coupling = 0.6;
uniform float excitation = 0.0;
varying vec3 local_eye;
varying vec3 local_surface;
float bounded_density(vec3 p, vec4 f, float memory) {
	vec3 q = p / extent;
	float border = dot(q, q);
	float envelope = 1.0 - smoothstep(0.45, 1.0, border);
	vec2 velocity = (f.rg * 2.0 - vec2(1.0)) * coupling;
	float pressure = f.b * coupling;
	float t = phase_time * 0.14;
	float d;
	if (mode == 1) {
		// Cross-product phase follows the sampled circulation: multiple field
		// centres leave multiple local ridges, rather than one unrelated spiral.
		float circulation = p.x * velocity.y - p.y * velocity.x;
		float sheet = sin(circulation * 4.5 - t * (0.4 + flow)) + pressure * 0.6;
		d = exp(-sheet * sheet * 14.0) * exp(-p.z * p.z * 0.8);
		d *= 0.28 + length(velocity) + memory * 0.6;
	} else if (mode == 2) {
		float curtain = sin(p.x * 0.65 + velocity.y + t) * (0.8 + storm);
		float band = p.z - curtain;
		d = exp(-band * band * 6.0) * (0.35 + memory * 1.1 + pressure * pressure * 0.4);
		d *= 0.4 + pow(0.5 + 0.5 * sin(p.x * 6.0 + p.y * 0.7 - t * 2.0), 3.0);
	} else {
		float river_y = sin(p.x * 0.55 - t) * (1.0 + storm * 0.5) + velocity.y;
		float river_z = sin(p.x * 0.31 + t * 0.7) * 0.8;
		float y = p.y - river_y;
		float z = p.z - river_z;
		d = exp(-y * y * 0.65 - z * z * 1.2) * (0.35 + pressure * 0.4 + memory * coupling);
		d *= 0.65 + 0.35 * sin(p.x * 2.4 + p.y * 3.1 + p.z * 2.0 - t * (3.0 + flow));
	}
	return max(0.0, d) * envelope * density;
}
void vertex() {
	local_surface = VERTEX;
	local_eye = (world_to_volume * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	vec3 ray = normalize(local_surface - local_eye);
	vec3 safe_ray = mix(vec3(-1.0), vec3(1.0), step(vec3(0.0), ray)) * max(abs(ray), vec3(0.00001));
	vec3 t0 = (-extent - local_eye) / safe_ray;
	vec3 t1 = (extent - local_eye) / safe_ray;
	vec3 near_t = min(t0, t1);
	vec3 far_t = max(t0, t1);
	float begin = max(max(near_t.x, near_t.y), max(near_t.z, 0.0));
	float end = min(min(far_t.x, far_t.y), far_t.z);
	float scene_depth = texture(depth_texture, SCREEN_UV).r;
	if (scene_depth > 0.000001) {
		vec4 view_p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
		view_p /= view_p.w;
		vec3 scene_p = (world_to_volume * INV_VIEW_MATRIX * view_p).xyz;
		end = min(end, dot(scene_p - local_eye, ray));
	}
	// The envelope is exactly zero outside the normalized unit ellipsoid.
	// Adaptive mode intersects it analytically after opaque-depth clipping,
	// then budgets midpoint samples using the original reference spacing.
	int active_steps = march_steps;
	if (adaptive_sampling && end > begin) {
		float reference_span = end - begin;
		vec3 o = local_eye / extent;
		vec3 d = ray / extent;
		float aa = dot(d, d);
		float bb = dot(o, d);
		float cc = dot(o, o) - 1.0;
		float discriminant = bb * bb - aa * cc;
		if (discriminant <= 0.0) {
			end = begin;
		} else {
			float root = sqrt(discriminant);
			begin = max(begin, (-bb - root) / aa);
			end = min(end, (-bb + root) / aa);
			active_steps = clamp(int(ceil(float(march_steps) * max(0.0, end - begin) / reference_span)), 1, march_steps);
		}
	}
	float transmittance = 1.0;
	vec3 radiance = vec3(0.0);
	float ds = max(end - begin, 0.0) / float(active_steps);
	float shaft = pow(max(dot(ray, normalize(vec3(0.5, 0.3, -1.0))), 0.0), 8.0);
	for (int i = 0; i < 40; i++) {
		if (i >= active_steps || transmittance < 0.025 || ds <= 0.0) { break; }
		vec3 p = local_eye + ray * (begin + (float(i) + 0.5) * ds);
		// Skip work known to have precisely zero density, including in reference mode.
		vec3 envelope_point = p / extent;
		if (dot(envelope_point, envelope_point) >= 1.0) { continue; }
		vec2 uv = xeno_nodal_grid_uv(p.xy / (extent.xy * 2.0) + vec2(0.5), textureSize(history_map, 0));
		vec4 field = texture(field_map, uv);
		float memory = texture(history_map, uv).r;
		float alpha = 1.0 - exp(-bounded_density(p, field, memory) * ds * 0.42);
		vec3 emission = mix(tint, vec3(0.86, 0.42, 0.20), clamp(memory * 0.65 + field.b * coupling * 0.2, 0.0, 0.75));
		emission *= 0.55 + shaft * 0.9 + excitation * memory * 0.9;
		radiance += transmittance * alpha * emission;
		transmittance *= 1.0 - alpha;
	}
	ALPHA = clamp(1.0 - transmittance, 0.0, 0.88);
	ALBEDO = radiance / max(1.0 - transmittance, 0.0001);
}
