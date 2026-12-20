shader_type spatial;
render_mode cull_back;

uniform bool emission_enabled = true;
uniform vec3 ink_color : source_color = vec3(0.020, 0.028, 0.044);
uniform float visor_emission_strength = 3.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec4 v_color;
varying float v_spec_amount;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
}

void fragment() {
	bool is_emissive = (v_color.a < 0.5);
	vec3 final_albedo = v_color.rgb;
	vec3 final_emission = vec3(0.0);
	float final_roughness = is_emissive ? 0.22 : 0.72;
	float final_specular = is_emissive ? 0.70 : 0.34;

	if (is_emissive && emission_enabled) {
		final_emission = v_color.rgb * visor_emission_strength;
	}

	v_spec_amount = final_specular;

	ALBEDO = final_albedo;
	EMISSION = final_emission;
	ROUGHNESS = final_roughness;
	SPECULAR = final_specular;
}

void light() {
	if (v_color.a >= 0.5) {
		float ndotl = max(dot(NORMAL, LIGHT), 0.0);
		float lit = ndotl * ATTENUATION;

		// Neo Cyberpunk cel step + pen-and-ink cross-hatching in shadows
		float cel = (smoothstep(0.02, 0.16, lit) * 0.45 + smoothstep(0.30, 0.62, lit) * 0.55) * smoothstep(0.0, 0.04, ATTENUATION);
		vec2 hp = world_pos.xy * 4.5 + world_pos.zy * 2.5;
		float hatch1 = step(0.72, fract((hp.x + hp.y) * 0.65));
		float hatch2 = step(0.78, fract((hp.x - hp.y) * 0.65));
		float shadow_zone = 1.0 - smoothstep(0.08, 0.36, lit);
		float hatch_darken = 1.0 - shadow_zone * (hatch1 * 0.36 + hatch2 * 0.22);

		DIFFUSE_LIGHT += LIGHT_COLOR * (cel * 0.31831) * hatch_darken;
		float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.6);
		DIFFUSE_LIGHT += LIGHT_COLOR * rim * 0.22 * ATTENUATION;

		vec3 h = normalize(LIGHT + VIEW);
		float ndoth = max(dot(NORMAL, h), 0.0);
		float shininess = mix(8.0, 64.0, 1.0 - ROUGHNESS);
		float spec = pow(ndoth, shininess) * v_spec_amount * ATTENUATION * step(0.02, ndotl);
		SPECULAR_LIGHT += LIGHT_COLOR * spec * 0.40;
	}
}
