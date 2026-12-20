shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform vec3 streak_color : source_color = vec3(0.86, 0.93, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.42;
uniform float dash_freq : hint_range(0.5, 6.0) = 2.5;

void vertex() {
	vec3 cam_xz = vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z);
	if (dot(cam_xz, cam_xz) < 1e-5) {
		cam_xz = vec3(0.0, 0.0, 1.0);
	}
	vec3 cam_forward = normalize(cam_xz);
	vec3 cam_right = normalize(cross(vec3(0.0, 1.0, 0.0), cam_forward));
	vec3 up_slanted = normalize(vec3(0.14, 1.0, 0.08));
	vec3 forward = normalize(cross(cam_right, up_slanted));

	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(cam_right * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(up_slanted * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(forward * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	float edge_x = 1.0 - smoothstep(0.15, 0.5, abs(UV.x - 0.5));
	float edge_y = smoothstep(0.0, 0.14, UV.y) * (1.0 - smoothstep(0.84, 1.0, UV.y));
	float dash = step(0.28, fract(UV.y * dash_freq + sin(UV.x * 6.283) * 0.1));

	ALBEDO = mix(streak_color, vec3(0.61, 0.85, 1.0), UV.y * 0.35);
	ALPHA = edge_x * edge_y * dash * opacity;
}
