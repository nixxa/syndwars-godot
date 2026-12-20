shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, repeat_disable, filter_nearest;

uniform vec3 ink_color : source_color = vec3(0.015, 0.022, 0.036);
uniform float ink_strength : hint_range(0.0, 1.0) = 0.94;
uniform float outline_thickness : hint_range(0.5, 3.0) = 1.45;
uniform float depth_threshold : hint_range(0.005, 0.25) = 0.012;
uniform float normal_threshold : hint_range(0.05, 1.0) = 0.18;
uniform float fade_start_m : hint_range(20.0, 300.0) = 160.0;
uniform float fade_end_m : hint_range(60.0, 600.0) = 360.0;
uniform float paper_grain_strength : hint_range(0.0, 0.15) = 0.008;

float sample_linear_depth(vec2 uv, mat4 inv_proj) {
	float raw_d = texture(depth_texture, uv).r;
	vec3 ndc = vec3(uv * 2.0 - 1.0, raw_d);
	vec4 view = inv_proj * vec4(ndc, 1.0);
	float w = (abs(view.w) > 1e-5) ? view.w : 1e-5;
	return clamp(-view.z / w, 0.05, 2000.0);
}

vec3 sample_view_normal(vec2 uv) {
	vec3 n = texture(normal_roughness_texture, uv).rgb * 2.0 - 1.0;
	float len = length(n);
	return (len > 1e-4) ? (n / len) : vec3(0.0, 0.0, 1.0);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 texel = outline_thickness / max(VIEWPORT_SIZE, vec2(1.0));

	vec3 screen_col = texture(screen_texture, uv).rgb;
	float center_depth = sample_linear_depth(uv, INV_PROJECTION_MATRIX);
	vec3 center_normal = sample_view_normal(uv);

	vec2 uv_r = clamp(uv + vec2(texel.x, 0.0), vec2(0.0), vec2(1.0));
	vec2 uv_l = clamp(uv - vec2(texel.x, 0.0), vec2(0.0), vec2(1.0));
	vec2 uv_u = clamp(uv + vec2(0.0, texel.y), vec2(0.0), vec2(1.0));
	vec2 uv_d = clamp(uv - vec2(0.0, texel.y), vec2(0.0), vec2(1.0));
	vec2 uv_ru = clamp(uv + vec2(texel.x, texel.y), vec2(0.0), vec2(1.0));
	vec2 uv_ld = clamp(uv - vec2(texel.x, texel.y), vec2(0.0), vec2(1.0));
	vec2 uv_lu = clamp(uv + vec2(-texel.x, texel.y), vec2(0.0), vec2(1.0));
	vec2 uv_rd = clamp(uv + vec2(texel.x, -texel.y), vec2(0.0), vec2(1.0));

	float dr = sample_linear_depth(uv_r, INV_PROJECTION_MATRIX);
	float dl = sample_linear_depth(uv_l, INV_PROJECTION_MATRIX);
	float du = sample_linear_depth(uv_u, INV_PROJECTION_MATRIX);
	float dd = sample_linear_depth(uv_d, INV_PROJECTION_MATRIX);
	float dru = sample_linear_depth(uv_ru, INV_PROJECTION_MATRIX);
	float dld = sample_linear_depth(uv_ld, INV_PROJECTION_MATRIX);
	float dlu = sample_linear_depth(uv_lu, INV_PROJECTION_MATRIX);
	float drd = sample_linear_depth(uv_rd, INV_PROJECTION_MATRIX);

	float max_depth_cardinal = max(
		max(abs(dr - center_depth), abs(dl - center_depth)),
		max(abs(du - center_depth), abs(dd - center_depth))
	);
	float max_depth_diag = max(
		max(abs(dru - center_depth), abs(dld - center_depth)),
		max(abs(dlu - center_depth), abs(drd - center_depth))
	);
	float rel_depth_diff = max(max_depth_cardinal, max_depth_diag * 0.85) / max(center_depth, 1.0);
	float depth_edge = smoothstep(depth_threshold, depth_threshold * 2.1, rel_depth_diff);

	vec3 nr = sample_view_normal(uv_r);
	vec3 nl = sample_view_normal(uv_l);
	vec3 nu = sample_view_normal(uv_u);
	vec3 nd = sample_view_normal(uv_d);
	vec3 nru = sample_view_normal(uv_ru);
	vec3 nld = sample_view_normal(uv_ld);
	vec3 nlu = sample_view_normal(uv_lu);
	vec3 nrd = sample_view_normal(uv_rd);

	float max_norm_cardinal = max(
		max(1.0 - dot(center_normal, nr), 1.0 - dot(center_normal, nl)),
		max(1.0 - dot(center_normal, nu), 1.0 - dot(center_normal, nd))
	);
	float max_norm_diag = max(
		max(1.0 - dot(center_normal, nru), 1.0 - dot(center_normal, nld)),
		max(1.0 - dot(center_normal, nlu), 1.0 - dot(center_normal, nrd))
	);
	float normal_edge = smoothstep(normal_threshold, normal_threshold * 1.75, max(max_norm_cardinal, max_norm_diag * 0.85));

	float dist_atten = 1.0 - smoothstep(fade_start_m, max(fade_end_m, fade_start_m + 1.0), center_depth);
	float edge = clamp(max(depth_edge, normal_edge * 0.90), 0.0, 1.0) * dist_atten;

	// Subtle screen-space paper grain concentrated in darker marker washes
	float luma = dot(screen_col, vec3(0.299, 0.587, 0.114));
	float grain = (hash12(floor(FRAGCOORD.xy)) - 0.5) * paper_grain_strength * (1.0 - smoothstep(0.05, 0.65, luma));
	vec3 washed_col = clamp(screen_col + vec3(grain), vec3(0.0), vec3(4.0));

	ALBEDO = mix(washed_col, ink_color, edge * ink_strength);
}
