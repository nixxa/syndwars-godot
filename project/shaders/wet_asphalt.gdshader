shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex_nearest : source_color, filter_nearest, repeat_enable;
uniform sampler2D albedo_tex_linear : source_color, filter_linear, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_nearest, repeat_enable;

uniform bool use_texture = true;
uniform bool has_emission = false;
uniform vec4 fallback_color : source_color = vec4(0.16, 0.17, 0.19, 1.0);
uniform bool use_linear_filter = false;
uniform bool unshaded_retro = false;
uniform bool emission_enabled = true;
uniform float emission_strength = 1.6;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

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
		float n_coarse = value_noise(v_world_pos.xz * 0.085);
		float n_detail = value_noise(v_world_pos.xz * 0.34);
		float puddle_field = n_coarse * 0.72 + n_detail * 0.28;
		float puddle = smoothstep(0.58, 0.74, puddle_field);

		if (puddle > 0.02) {
			float rx = cos(v_world_pos.x * 2.1 + TIME * 3.4) * sin(v_world_pos.z * 1.9 - TIME * 2.7) * 0.025 * puddle;
			float rz = sin(v_world_pos.x * 1.8 - TIME * 2.9) * cos(v_world_pos.z * 2.2 + TIME * 3.1) * 0.025 * puddle;
			NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(rx, 0.0, rz));
		}

		// Wet patches slightly darken asphalt albedo without metallic tint
		ALBEDO = tex_col * mix(1.0, 0.78, puddle);
		METALLIC = 0.0;
		ROUGHNESS = mix(0.82, 0.28, puddle);
		SPECULAR = mix(0.30, 0.40, puddle);
		EMISSION = (emission_enabled && has_emission) ? em_col * emission_strength : vec3(0.0);
	}
}
