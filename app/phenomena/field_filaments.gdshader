shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://phenomena/field_common.gdshaderinc"

varying float pixel_extent;
varying float strip_side;
varying float strand_seed;
varying float path_coordinate;
varying float field_pressure;
varying float line_energy;

// Authored field skeletons. These are analytic curves with common vortex and
// pressure drivers, not claims of exact streamlines from a numerical solver.
vec3 path_at(float u, float row) {
	float index = floor(row*strand_count);
	float fraction = fract(index*0.61803398875 + seed_phase*0.03);
	vec3 p;
	if (kind == 0) {
		int family = int(mod(index,4.0));
		float polarity = mod(float(family),2.0)<0.5 ? 1.0 : -1.0;
		vec3 center = vortex_center(family);
		float radius = 0.35 + fraction*1.7;
		float a = u*TAU*(1.0+floor(fraction*2.0)) + index*0.59 + transport_time*0.22*polarity;
		float breathe = 1.0 + storm*0.14*sin(a*2.0-field_time*0.6);
		p = center + vec3(cos(a)*radius*breathe,sin(a)*radius*breathe*0.75,(u-0.5)*3.7+sin(a*2.0+field_time*0.2)*0.26);
		if (mod(index,7.0)<0.5) {
			vec3 next = vortex_center((family+1)%4);
			p = mix(center,next,u)+vec3(sin(u*PI)*cos(a)*0.5,sin(u*PI)*sin(a)*0.5,sin(u*PI)*1.5);
		}
	} else if (kind == 1) {
		float x = (u-0.5)*14.0;
		float layer = floor(fraction*5.0);
		float cross_section = fract(fraction*5.0)-0.5;
		float front = sin(x*0.38-field_time*0.23+seed_phase);
		p = vec3(x,front*(1.0+storm*0.8)+(layer-2.0)*0.58+cross_section*0.45,
			cos(x*0.36+field_time*0.15+layer*0.43)*1.1+cross_section*2.1);
		p.y += sin(x*0.8-transport_time*0.5+layer)*0.22*storm;
		p.z += sin(x*0.64-field_time*0.11+fraction*TAU)*0.35;
	} else if (kind == 2) {
		vec2 domain = mod(index,4.0)<0.5 ? vec2(row,u) : vec2(u,row);
		p = membrane_at(domain);
		p.z += 0.018;
	} else {
		float x = (u-0.5)*12.4;
		float y = (row-0.5)*7.2;
		vec2 defect = vec2((1.2+chaos*1.6)*sin(field_time*(0.1+chaos*0.12)+seed_phase),
			(0.7+chaos*0.8)*cos(field_time*(0.08+chaos*0.08)));
		vec2 da = vec2(x,y)-defect;
		vec2 db = vec2(x,y)+defect;
		float phase = atan(da.y,da.x)-atan(db.y,db.x);
		float front = x*(0.65+chaos*0.8)+y*(0.15+chaos*0.35)-transport_time*0.55+phase;
		float ridge = sin(front);
		p = vec3(x,y+ridge*storm*0.3,ridge*(0.35+storm*0.7));
		p.z += cos(y*1.5+x*0.3-field_time*0.2)*0.18;
	}
	if (kind != 2) { p += pulse_displacement(p); }
	return p;
}

void vertex() {
	strand_seed = VERTEX.y;
	path_coordinate = UV.x;
	strip_side = UV.y*2.0-1.0;
	vec3 p = path_at(UV.x,VERTEX.y);
	vec3 tangent = path_at(UV.x+0.001,VERTEX.y)-path_at(UV.x-0.001,VERTEX.y);
	vec4 view_point = MODELVIEW_MATRIX*vec4(p,1.0);
	vec4 clip = PROJECTION_MATRIX*view_point;
	vec4 clip_tangent = PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(tangent,0.0);
	vec2 screen_tangent = (clip_tangent.xy*clip.w-clip.xy*clip_tangent.w)*VIEWPORT_SIZE;
	float tangent_length = length(screen_tangent);
	vec2 screen_normal = tangent_length>0.000001 ? vec2(-screen_tangent.y,screen_tangent.x)/tangent_length : vec2(1.0,0.0);
	pixel_extent = line_width*0.5+0.75;
	clip.xy += screen_normal*strip_side*pixel_extent*2.0/VIEWPORT_SIZE*clip.w;
	POSITION = clip;
	VERTEX = view_point.xyz;
	NORMAL = vec3(0.0,0.0,1.0);
	field_pressure = pressure_at(p);
	float pulse = 0.5+0.5*cos(TAU*(UV.x*3.0-transport_time*0.11)+floor(strand_seed*strand_count)*0.17);
	line_energy = 0.38+pow(pulse,10.0)*1.6;
}

void fragment() {
	float coverage = clamp(line_width*0.5+0.5-abs(strip_side)*pixel_extent,0.0,min(line_width,1.0));
	float distribution = fract(floor(strand_seed*strand_count)*0.61803398875);
	float selected = step(distribution,0.15+density*0.85);
	float edge = smoothstep(0.0,0.025,path_coordinate)*(1.0-smoothstep(0.975,1.0,path_coordinate));
	vec3 warm = vec3(1.0,0.57,0.25);
	float stress = clamp(abs(field_pressure)*0.48,0.0,1.0);
	vec3 tint = mix(field_tint.rgb,warm,stress*0.65);
	if (kind == 3) {
		tint = mix(vec3(0.35,0.72,1.0),vec3(1.0,0.39,0.60),smoothstep(-0.3,0.7,field_pressure));
	}
	ALBEDO = tint*(line_energy+0.24);
	ALPHA = coverage*opacity*selected*edge*(kind == 2 ? 0.66 : 1.0);
}
