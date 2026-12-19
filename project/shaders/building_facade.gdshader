shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex_nearest : source_color, filter_nearest, repeat_enable;
uniform sampler2D albedo_tex_linear : source_color, filter_linear, repeat_enable;
uniform sampler2D emission_tex : source_color, filter_nearest, repeat_enable;

uniform bool use_texture = true;
uniform bool has_emission = false;
uniform vec4 fallback_color : source_color = vec4(0.22, 0.25, 0.30, 1.0);
uniform bool use_linear_filter = false;
uniform bool unshaded_retro = false;
uniform bool emission_enabled = true;
uniform float emission_strength = 1.6;

vec3 sample_albedo(vec2 uv) {
	if (!use_texture) {
		return fallback_color.rgb;
	}
	return use_linear_filter ? texture(albedo_tex_linear, uv).rgb : texture(albedo_tex_nearest, uv).rgb;
}

void fragment() {
	vec3 tex_col = sample_albedo(UV);
	vec3 em_col = has_emission ? texture(emission_tex, UV).rgb : vec3(0.0);
	float em_luma = max(em_col.r, max(em_col.g, em_col.b));
	float window_mask = has_emission ? smoothstep(0.08, 0.45, em_luma) : 0.0;

	if (unshaded_retro) {
		ALBEDO = vec3(0.0);
		METALLIC = 0.0;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		EMISSION = tex_col * 0.92 + ((emission_enabled && has_emission) ? em_col * 0.45 : vec3(0.0));
	} else {
		ALBEDO = tex_col;
		METALLIC = 0.0;
		ROUGHNESS = mix(0.86, 0.20, window_mask);
		SPECULAR = mix(0.22, 0.45, window_mask);
		EMISSION = (emission_enabled && has_emission) ? em_col * emission_strength : vec3(0.0);
	}
}
