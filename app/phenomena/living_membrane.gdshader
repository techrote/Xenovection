shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

#include "res://rendering/optical/generated_optical_contract.gdshaderinc"

// Optical state is deposited by actual organisms on a persistent 32×32 field.
// RGB film response is artistic, not calibrated spectral transport/refraction.
uniform sampler2D state_texture : filter_linear, repeat_disable;
uniform vec2 domain_extent = vec2(14.0, 8.0);
uniform float terrain_height = 1.4;
uniform float life_time = 0.0;
uniform float film_amount = 0.4;
uniform float storm = 0.3;
uniform float temperature = 0.45;
uniform float tension = 0.45;
uniform bool canopy = false;
uniform int mode = 0;
uniform int material_style = 0; // 0 inherited, 1 glass lamellae, 2 mineral accretions, 3 signal-gated luminous film
// Session-local inspection of the existing numerical texture. Zero preserves
// authored optical materials; no separate mesh, texture, or simulation exists.
uniform int habitat_view = 0; // 1 resource, 2 signal, 3 deposition, 4 scars
// Optional presentation boundary for new world profiles. The inherited
// material and every literal scalar diagnostic retain their full domain.
uniform float terrain_edge_feather = 0.0;
varying vec4 living_state;
varying vec2 landscape_uv;
varying vec3 world_point;
varying vec3 local_point;

void vertex() {
	living_state = INSTANCE_CUSTOM;
	vec3 p = VERTEX;
	if (!canopy) {
		p.xy *= domain_extent;
		vec4 state = textureLod(state_texture, UV, 0.0);
		p.z = terrain_height * (0.18 * sin(UV.x * 9.0 + UV.y * 6.0) + 0.11 * cos(UV.y * 12.0 - UV.x * 3.0)) - 0.67;
		p.z += state.b * terrain_height * 0.22 - state.a * 0.20;
		if (material_style == 2) {
			// Mineral facets rise only where persistent deposition exists.
			float facet = 1.0 - abs(sin(UV.x * 81.0 + UV.y * 47.0));
			p.z += terrain_height * 0.34 * state.b * state.b * facet;
		}
		p.z += (0.02 + storm * 0.08) * sin(UV.x * 14.0 + UV.y * 6.0 - life_time * 0.45) * state.b;
		landscape_uv = UV;
	} else {
		float rr = dot(p.xy, p.xy) * 4.0;
		p.z = (1.0 - rr) * (0.28 + living_state.g * 0.32);
		p.z += sin(atan(p.y, p.x) * 7.0 + life_time * 0.24 + living_state.r * TAU) * rr * 0.045 * (1.0 + storm);
		vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		landscape_uv = vec2(center.x / domain_extent.x + 0.5, 0.5 - center.y / domain_extent.y);
	}
	VERTEX = p;
	local_point = p;
	world_point = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	vec4 state = texture(state_texture, landscape_uv);
	if (!canopy && habitat_view > 0) {
		float value = habitat_view == 1 ? state.r : (habitat_view == 2 ? state.g : (habitat_view == 3 ? state.b : state.a));
		value = clamp(value, 0.0, 1.0);
		// Dark blue -> cyan -> amber is one continuous normalized 0..1 ramp.
		// Keep the scale identical between all four quantities. Diagnostic colour
		// and opacity deliberately bypass artistic optical mix and film amount.
		vec3 low = vec3(0.035, 0.055, 0.15);
		vec3 middle = vec3(0.04, 0.66, 0.76);
		vec3 high = vec3(1.0, 0.79, 0.23);
		ALBEDO = value < 0.5 ? mix(low, middle, value * 2.0) : mix(middle, high, (value - 0.5) * 2.0);
		ALPHA = 0.78;
	} else {
		float deposited = state.b;
		float signal = state.g;
		float scar = state.a;
		vec3 normal_view = cross(dFdx(VERTEX), dFdy(VERTEX));
		normal_view /= max(length(normal_view), 0.000001);
		float facing = abs(dot(normal_view, normalize(-VERTEX)));
		float rim = pow(1.0 - facing, 2.0);
		float thickness = 0.09 + deposited * 0.65 + living_state.g * (canopy ? 0.26 : 0.0);
		vec3 spectral = xeno_film_response(thickness, max(0.15, facing),
			temperature * 1.6 + signal * 2.0 + living_state.r * 0.7, 1.38, 0.42, 0.35);
		vec3 cool = mode == 1 ? vec3(0.22, 0.35, 0.62) : vec3(0.12, 0.42, 0.34);
		if (mode == 2) { cool = vec3(0.12, 0.23, 0.34); }
		vec3 colour = mix(cool, spectral * 0.72, 0.55) * (0.42 + rim * 0.55 + deposited * 0.24);
		float alpha;
		if (canopy) {
			vec2 q = (UV - vec2(0.5)) * 2.0;
			float radius = length(q);
			float boundary = 1.0 - smoothstep(0.90, 1.0, radius);
			float veins = pow(0.5 + 0.5 * cos(atan(q.y, q.x) * (mode == 2 ? 6.0 : 12.0) + radius * 4.0), 12.0);
			float ring = 1.0 - smoothstep(0.025, 0.07, abs(radius - 0.85));
			float pore_field = sin(q.x * 19.0 + sin(q.y * 13.0)) * cos(q.y * 16.0 - q.x * 3.0);
			float pores = smoothstep(0.06, 0.36, abs(pore_field) + tension * 0.15);
			alpha = boundary * (0.04 + film_amount * 0.30 + rim * 0.18 + veins * 0.05 + ring * 0.12) * mix(0.22, 1.0, pores) * (1.0 - scar * 0.85);
			if (mode == 3) { alpha *= 0.65; }
			colour += (veins * 0.13 + ring * 0.22) * vec3(0.36, 0.72, 0.79);
			colour += living_state.b * vec3(1.3, 0.75, 0.2) * (veins * 0.4 + 0.4);
			if (material_style == 1) {
				// Narrow translucent lamellae with bright refractive edges and a central vein.
				float vein = 1.0 - smoothstep(0.025, 0.14, abs(q.y));
				alpha = boundary * (0.025 + film_amount * 0.10 + rim * 0.26 + vein * 0.12 + ring * 0.15) * (1.0 - scar);
				colour = spectral * (0.32 + rim * 0.8) + vec3(0.36, 0.72, 0.89) * (ring * 0.45 + vein * 0.3);
			}
		} else {
			float formed = smoothstep(0.035, 0.28, deposited);
			float contours = pow(0.5 + 0.5 * cos(deposited * 38.0 + state.r * 3.0), 15.0);
			alpha = formed * film_amount * (0.20 + rim * 0.5 + contours * 0.3) * (1.0 - scar);
			colour += contours * vec3(0.18, 0.48, 0.49) * formed;
			colour += signal * vec3(0.36, 0.22, 0.06);
			if (material_style == 1) {
				float dense = smoothstep(0.22, 0.64, deposited);
				alpha = film_amount * dense * (0.12 + contours * 0.26 + rim * 0.20) * (1.0 - scar);
				colour = spectral * (0.25 + rim * 0.6) + contours * vec3(0.18, 0.46, 0.75);
			} else if (material_style == 2) {
				// Grain and facet bands are spatially gated by actual accreted matter.
				vec2 grain_uv = landscape_uv * vec2(91.0, 71.0);
				float grain = pow(0.5 + 0.5 * sin(grain_uv.x + sin(grain_uv.y)), 5.0);
				float accretion = smoothstep(0.12, 0.48, deposited);
				float facet = pow(0.5 + 0.5 * cos(deposited * 49.0 + grain_uv.y * 0.21), 9.0);
				alpha = accretion * film_amount * (0.55 + 0.35 * grain) * (1.0 - scar);
				colour = mix(vec3(0.16, 0.28, 0.25), vec3(0.8, 0.56, 0.27), grain * 0.55 + facet * 0.35);
				colour += spectral * (facet * 0.32 + rim * 0.45) + signal * vec3(0.12, 0.45, 0.20);
			}
		}
		if (material_style == 3) {
			// No additional render pass: actual numerical signal and deposit gate light.
			float habitat = smoothstep(0.04, 0.42, deposited) * (1.0 - scar);
			float pulse = smoothstep(0.08, 0.58, signal) * habitat;
			float nourishment = clamp(state.r, 0.0, 1.0);
			colour = mix(colour, spectral * 0.45, 0.35) + pulse * mix(vec3(0.10, 0.75, 0.84), vec3(0.92, 0.46, 0.12), nourishment);
			alpha = max(alpha * 0.72, habitat * film_amount * (0.15 + 0.55 * pulse));
		}
		ALBEDO = colour;
		ALPHA = clamp(alpha, 0.0, 0.78);
		if (xeno_optical_mix > 0.0001) {
			vec3 n_world = normalize((INV_VIEW_MATRIX * vec4(normal_view, 0.0)).xyz);
			vec4 shared = xeno_generated_optics(ALBEDO, ALPHA, local_point, world_point,
				n_world, CAMERA_POSITION_WORLD - world_point, deposited * 2.6 + signal * 1.7);
			ALBEDO = shared.rgb + colour * 0.18;
			ALPHA = shared.a;
		}
		if (!canopy && terrain_edge_feather > 0.0) {
			vec2 edge_distance = min(landscape_uv, vec2(1.0) - landscape_uv);
			float boundary = smoothstep(0.0, min(terrain_edge_feather, 0.08), min(edge_distance.x, edge_distance.y));
			ALPHA *= boundary;
		}
	}
}
