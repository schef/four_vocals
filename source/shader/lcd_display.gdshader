shader_type canvas_item;

uniform vec4 background_color : source_color = vec4(0.62, 0.72, 0.45, 1.0);
uniform vec4 grid_color : source_color = vec4(0.05, 0.11, 0.045, 0.08);
uniform vec4 scanline_color : source_color = vec4(0.0, 0.0, 0.0, 0.04);
uniform vec4 inner_shadow_color : source_color = vec4(0.0, 0.0, 0.0, 0.32);
uniform float cell_size = 4.0;
uniform float line_width = 1.0;
uniform float scanline_size = 3.0;
uniform float corner_radius = 0.055;
uniform float shadow_start = 0.93;
uniform float shadow_end = 1.0;

void fragment() {
	vec2 p = abs(UV - vec2(0.5)) * 2.0;
	vec2 corner = p - vec2(1.0 - corner_radius);
	float rounded_distance = length(max(corner, vec2(0.0))) - corner_radius;
	if (rounded_distance > 0.0) {
		discard;
	}
	vec2 grid = mod(FRAGCOORD.xy, vec2(cell_size));
	float grid_line = max(1.0 - step(line_width, grid.x), 1.0 - step(line_width, grid.y));
	float scanline = 1.0 - step(1.0, mod(FRAGCOORD.y, scanline_size));
	float edge = max(p.x, p.y);
	float corner_shadow = length(p) / 1.41421356;
	float shadow_amount = max(smoothstep(shadow_start, shadow_end, edge), smoothstep(shadow_start, shadow_end, corner_shadow));
	vec4 color = background_color;
	color.rgb = mix(color.rgb, grid_color.rgb, grid_line * grid_color.a);
	color.rgb = mix(color.rgb, scanline_color.rgb, scanline * scanline_color.a);
	color.rgb = mix(color.rgb, inner_shadow_color.rgb, shadow_amount * inner_shadow_color.a);
	COLOR = color;
}
