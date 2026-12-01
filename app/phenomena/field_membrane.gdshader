shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
#include "res://phenomena/field_common.gdshaderinc"
varying vec3 surface_position;
varying float pressure;

void vertex() {
	VERTEX = membrane_at(UV);
	surface_position = VERTEX;
	pressure = pressure_at(VERTEX);
}

void fragment() {
	vec3 normal_raw = cross(dFdx(VERTEX),dFdy(VERTEX));
	vec3 n = normal_raw/max(length(normal_raw),0.00001);
	vec3 v = normalize(-VERTEX);
	float facing = abs(dot(n,v));
	float fresnel = pow(1.0-facing,2.4);
	vec3 illumination = normalize(vec3(cos(field_time*0.11),0.8,sin(field_time*0.11)+0.6));
	float lobe = pow(abs(dot(n,illumination)),7.0);
	// Three-band artistic stress response, not calibrated spectral transport.
	vec3 spectral = 0.52+0.43*cos((1.7+pressure*2.4+facing*1.5)*vec3(1.0,1.29,1.61));
	vec3 tint = mix(field_tint.rgb,spectral,0.6);
	float edge = smoothstep(0.0,0.05,UV.x)*smoothstep(0.0,0.05,UV.y)*(1.0-smoothstep(0.95,1.0,UV.x))*(1.0-smoothstep(0.95,1.0,UV.y));
	ALBEDO = tint*(0.26+lobe*0.9+fresnel*0.8)+vec3(0.2,0.31,0.39)*0.1;
	ALPHA = opacity*edge*(0.1+density*0.12+fresnel*0.16);
}
