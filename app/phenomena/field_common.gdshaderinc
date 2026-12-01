// Shared pressure equations: equivalent to field_dynamics.gd's sample_pressure.
// Eight bounded impulses provide propagation and fading memory. These are
// authored synthetic fields, not measurements or a Navier-Stokes solver.
uniform int kind = 0;
uniform float strand_count = 160.0;
uniform float field_time = 0.0;
uniform float transport_time = 0.0;
uniform float seed_phase = 0.0;
uniform float flow = 0.75;
uniform float storm = 0.35;
uniform float tension = 0.55;
uniform float memory = 0.65;
uniform float coupling = 0.7;
uniform float density = 0.72;
uniform float decay = 0.35;
uniform float chaos = 0.25;
uniform float line_width = 0.55;
uniform float opacity = 0.76;
uniform vec4 field_tint : source_color = vec4(0.28,0.82,0.91,1.0);
uniform int source_count = 0;
uniform vec4 sources[8];
uniform float source_ages[8];

vec3 vortex_center(int i) {
	float angle = float(i) * PI * 0.5 + field_time * 0.13 + seed_phase * 0.12;
	float separation = 2.15 + 1.05 * sin(field_time * 0.19 + seed_phase);
	return vec3(cos(angle) * separation, sin(angle) * separation * 0.69,
		0.65 * sin(angle * 2.0 + field_time * 0.11));
}

float pressure_at(vec3 p) {
	float pressure = 0.0;
	for (int i=0; i<3; i++) {
		float a = float(i) * TAU / 3.0 + field_time * (0.13 + float(i) * 0.025) + seed_phase;
		vec2 center = vec2(cos(a) * 3.3, sin(a) * 2.1);
		float radius = length(p.xy-center);
		pressure += cos(radius * (1.15 + tension*1.8) - field_time*0.62 + float(i)) * exp(-radius*0.2)*0.43;
	}
	pressure *= 0.35 + storm*1.4;
	for (int i=0; i<8; i++) {
		if (i>=source_count) { break; }
		float radius = length(p.xy-sources[i].xy);
		float wave_radius = source_ages[i]*0.95;
		float band = (radius-wave_radius)*0.85;
		pressure += sources[i].w * exp(-band*band) * cos(radius*2.6-source_ages[i]*2.6);
	}
	return clamp(pressure,-3.0,3.0);
}

vec3 pulse_displacement(vec3 p) {
	vec3 result = vec3(0.0);
	for (int i=0; i<8; i++) {
		if (i>=source_count) { break; }
		vec3 q = p-sources[i].xyz;
		float rr = dot(q,q);
		float reach = exp(-rr*0.15)*sources[i].w;
		result += vec3(-q.y,q.x,sin(sqrt(rr)*2.0-source_ages[i]*2.6))*reach*0.28;
	}
	return result * (0.25+coupling*0.75);
}

vec3 membrane_at(vec2 domain) {
	// Square-to-disc mapping gives a bounded elliptical pressure drum rather
	// than an infinitely repeated rectangular shader sheet.
	vec2 q = domain*2.0-1.0;
	vec3 p = vec3(q.x*6.3*sqrt(1.0-q.y*q.y*0.5),q.y*3.5*sqrt(1.0-q.x*q.x*0.5),0.0);
	float edge = sin(domain.x*PI)*sin(domain.y*PI);
	p.z = pressure_at(p) * (0.45+storm*0.7) * edge;
	p.x += sin(domain.y*TAU+field_time*0.17)*0.25*edge*(1.0-tension);
	p.y += sin(domain.x*TAU-field_time*0.11)*0.18*edge;
	return p;
}
