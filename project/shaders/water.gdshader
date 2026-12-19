shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex_nearest : source_color, filter_nearest, repeat_enable;
uniform sampler2D albedo_tex_linear : source_color, filter_linear, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_nearest, repeat_enable;

uniform bool use_texture = true;
uniform bool has_emission = false;
uniform vec4 fallback_color : source_color = vec4(0.10, 0.14, 0.19, 1.0);
uniform bool use_linear_filter = false;
uniform bool unshaded_retro = false;
uniform bool emission_enabled = true;
uniform float emission_strength = 1.4;

varying vec3 v_world_pos;

vec3 sample_albedo(vec2 uv) {
	if (!use_texture) {
		return fallback_color.rgb;
	}
	return use_linear_filter ? texture(albedo_tex_linear, uv).rgb : texture(albedo_tex_nearest, uv).rgb;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 tex_col = sample_albedo(UV);
	vec3 em_col = has_emission ? texture(emission_tex, UV).rgb : vec3(0.0);

	if (unshaded_retro) {
		ALBEDO = vec3(0.0);
		METALLIC = 0.0;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		EMISSION = tex_col * 0.92 + ((emission_enabled && has_emission) ? em_col * 0.45 : vec3(0.0));
	} else {
		float w1 = sin(v_world_pos.x * 0.55 + TIME * 1.45) * cos(v_world_pos.z * 0.48 - TIME * 1.15);
		float w2 = sin(v_world_pos.x * 1.25 - v_world_pos.z * 1.05 + TIME * 2.15);
		float dwx = cos(v_world_pos.x * 0.55 + TIME * 1.45) * cos(v_world_pos.z * 0.48 - TIME * 1.15) * 0.055
			+ cos(v_world_pos.x * 1.25 - v_world_pos.z * 1.05 + TIME * 2.15) * 0.035;
		float dwz = -sin(v_world_pos.x * 0.55 + TIME * 1.45) * sin(v_world_pos.z * 0.48 - TIME * 1.15) * 0.055
			- cos(v_world_pos.x * 1.25 - v_world_pos.z * 1.05 + TIME * 2.15) * 0.030;

		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(dwx, 0.0, dwz));

		float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float fresnel = pow(1.0 - ndotv, 4.0);
		float wave_mod = 0.5 + 0.5 * (w1 * 0.65 + w2 * 0.35);

		ALBEDO = mix(tex_col, vec3(0.06, 0.11, 0.16), 0.28);
		METALLIC = 0.0;
		ROUGHNESS = mix(0.24, 0.16, clamp(wave_mod * 0.6 + fresnel * 0.4, 0.0, 1.0));
		SPECULAR = mix(0.35, 0.58, fresnel);
		EMISSION = (emission_enabled && has_emission) ? em_col * emission_strength : vec3(0.0);
	}
}
