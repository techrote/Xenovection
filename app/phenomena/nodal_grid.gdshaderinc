// Optical history is sampled at the endpoints of its finite world domain.
// Hardware linear texture sampling instead places texel centers at (i+.5)/N.
// Map nodal coordinates to those centers so visible fields agree with the CPU
// interpolation, including boundaries and positions outside the stored domain.
vec2 xeno_nodal_grid_uv(vec2 domain_uv, ivec2 grid_size) {
	vec2 dimensions = max(vec2(grid_size), vec2(1.0));
	return (clamp(domain_uv, vec2(0.0), vec2(1.0)) * (dimensions - vec2(1.0)) + vec2(0.5)) / dimensions;
}
