shader_type spatial;
render_mode cull_back;

uniform int material_mode = 0; // 0: brutalist facade/trim, 1: recessed windows, 2: neon signage
uniform sampler2D city_lightmap_tex : filter_linear, repeat_disable;
uniform sampler2D facade_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roof_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_building_textures = false;
uniform bool has_city_lightmap = false;
uniform float world_size_m = 512.0;
uniform float baked_light_strength = 1.15;
uniform bool emission_enabled = true;
uniform vec3 ink_color : source_color = vec3(0.020, 0.028, 0.044);
uniform float window_emission_strength = 1.95;
uniform float neon_emission_strength = 3.2;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 v_bump_normal;
varying vec4 v_color;
varying float v_spec_amount;
varying float v_baked_shadow;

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

float fbm2(vec2 p) {
	return 0.65 * value_noise(p) + 0.35 * value_noise(p * 2.17 + vec2(13.7, 29.3));
}

vec2 triplanar_uv(vec3 wp, vec3 wn) {
	vec3 an = abs(wn);
	if (an.y >= an.x && an.y >= an.z) {
		return wp.xz;
	}
	if (an.x >= an.z) {
		return wp.zy;
	}
	return wp.xy;
}

float canal_ledge_moss_height(vec3 wp) {
	float patch_macro = fbm2(wp.xz * 0.16 + vec2(1.7, 5.2));
	float patch_mid = fbm2(wp.xz * 1.15 + vec2(wp.y * 0.8, -wp.y * 0.6));
	float leaf_grain = value_noise(wp.xz * 6.4 + wp.y * 4.5) * 0.65 + value_noise(wp.xz * 14.0) * 0.35;
	return clamp(smoothstep(0.46, 0.72, patch_macro) * smoothstep(0.36, 0.68, patch_mid * 0.65 + leaf_grain * 0.35), 0.0, 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
}

void fragment() {
	vec2 puv = triplanar_uv(world_pos, world_normal);
	float is_wall = 1.0 - smoothstep(0.45, 0.75, abs(world_normal.y));

	vec3 final_albedo = v_color.rgb;
	vec3 final_emission = vec3(0.0);
	float final_roughness = 0.84;
	float final_specular = 0.24;
	v_baked_shadow = 1.0;
	v_bump_normal = NORMAL;

	if (material_mode == 0) {
		// Mode 0: Brutalist concrete panels, marker wash & rain weathering
		float wash_macro = fbm2(puv * 0.16);
		float wash_micro = fbm2(puv * 0.85 + vec2(7.1, 3.3));
		float paper_grain = (hash21(floor(puv * 9.0)) - 0.5) * 0.035;

		vec2 panel_uv = fract(vec2(puv.x / 3.0, puv.y / 3.5));
		float seam = min(min(panel_uv.x, 1.0 - panel_uv.x), min(panel_uv.y, 1.0 - panel_uv.y));
		float seam_ink = 1.0 - smoothstep(0.015, 0.045, seam);

		// Vertical rain streaks on wall faces
		float streak = value_noise(vec2(puv.x * 2.2, puv.y * 0.18));
		float streak_darken = mix(1.0, 0.78 + 0.22 * streak, is_wall * 0.75);

		vec3 base = v_color.rgb * (0.86 + 0.28 * wash_macro) * (0.92 + 0.16 * wash_micro) * streak_darken;
		float sat = max(max(v_color.r, v_color.g), v_color.b) - min(min(v_color.r, v_color.g), v_color.b);
		float is_moss = smoothstep(0.03, 0.10, sat) * step(v_color.r + 0.02, v_color.g);
		float is_road_surface = 1.0 - smoothstep(0.75, 0.82, v_color.a);
		float is_wet_asphalt = is_road_surface * (1.0 - smoothstep(0.55, 0.68, v_color.a));
		float is_canal_stone = smoothstep(0.87, 0.89, v_color.a) * (1.0 - smoothstep(0.92, 0.94, v_color.a));
		if (has_building_textures) {
			float is_roof = smoothstep(0.5, 0.9, world_normal.y);
			vec3 wall_sample = texture(facade_tex, puv * 0.14).rgb;
			vec3 roof_sample = texture(roof_tex, world_pos.xz * 0.12).rgb;
			vec3 tex_sample = mix(wall_sample, roof_sample, is_roof);
			float tex_luma = dot(tex_sample, vec3(0.299, 0.587, 0.114));
			vec3 tint = mix(vec3(1.0), v_color.rgb * 2.0, 0.42);
			vec3 textured_neutral = mix(base, tex_sample * tint * streak_darken, 0.80);
			vec3 textured_base = mix(textured_neutral, v_color.rgb * (0.65 + 0.70 * tex_luma), smoothstep(0.08, 0.24, sat));
			vec3 road_base = v_color.rgb * (0.78 + 0.34 * tex_luma) * (0.90 + 0.20 * wash_micro);
			base = mix(textured_base, road_base, is_road_surface);
		}
		float stone_moss = 0.0;
		if (is_canal_stone > 0.01) {
			float top_boost = mix(0.72, 1.18, smoothstep(0.4, 0.9, world_normal.y));
			float ledge_boost = mix(1.0, 1.25, 1.0 - smoothstep(-5.5, -2.0, world_pos.y));
			float mh = clamp(canal_ledge_moss_height(world_pos) * top_boost * ledge_boost, 0.0, 1.0);
			if (mh > 0.01) {
				float eps = 0.04;
				float gx = canal_ledge_moss_height(world_pos + vec3(eps, 0.0, 0.0))
					- canal_ledge_moss_height(world_pos - vec3(eps, 0.0, 0.0));
				float gz = canal_ledge_moss_height(world_pos + vec3(0.0, 0.0, eps))
					- canal_ledge_moss_height(world_pos - vec3(0.0, 0.0, eps));
				float gy = canal_ledge_moss_height(world_pos + vec3(0.0, eps, 0.0))
					- canal_ledge_moss_height(world_pos - vec3(0.0, eps, 0.0));
				vec3 bump_w = vec3(-gx, -gy * 0.5, -gz) * (4.2 * is_canal_stone);
				v_bump_normal = normalize(NORMAL + (VIEW_MATRIX * vec4(bump_w, 0.0)).xyz);
			}
			stone_moss = smoothstep(0.12, 0.45, mh) * is_canal_stone;
			vec3 c_moss_dark = vec3(0.024, 0.046, 0.018);
			vec3 c_moss_light = vec3(0.095, 0.145, 0.050);
			vec3 c_moss_col = mix(c_moss_dark, c_moss_light, clamp(mh * 1.25, 0.0, 1.0)) * (0.70 + 0.40 * mh);
			base = mix(base, c_moss_col, stone_moss * 0.94);
			seam_ink *= (1.0 - stone_moss);
		}
		if (is_moss > 0.01) {
			float leaf_dapple = fbm2(world_pos.xz * 3.2 + vec2(world_pos.y * 2.4, -world_pos.y * 1.7));
			float leaf_crevice = value_noise(world_pos.xz * 8.5 + world_pos.y * 6.0);
			vec3 moss_shade = v_color.rgb * (0.62 + 0.58 * leaf_dapple) * (0.80 + 0.30 * leaf_crevice);
			base = mix(base, moss_shade, is_moss);
			seam_ink *= (1.0 - is_moss);
		}
		seam_ink *= (1.0 - is_road_surface);
		float roof_lift = mix(1.0, 1.14, smoothstep(0.5, 0.9, world_normal.y) * (1.0 - is_road_surface) * (1.0 - is_canal_stone));
		base *= roof_lift;
		final_albedo = mix(base, ink_color, seam_ink * (has_building_textures ? 0.60 : 0.68));
		final_albedo = clamp(final_albedo + vec3(paper_grain), vec3(0.015), vec3(0.95));
		float combined_moss = max(is_moss, stone_moss);
		final_roughness = mix(mix(0.84, mix(0.55, 0.26, is_wet_asphalt), is_road_surface), 0.95, combined_moss);
		final_specular = mix(mix(0.24, mix(0.32, 0.74, is_wet_asphalt), is_road_surface), 0.06, combined_moss);
		if (has_city_lightmap) {
			vec2 lm_uv = clamp(world_pos.xz / max(world_size_m, 1.0), vec2(0.004), vec2(0.996));
			vec4 lm = texture(city_lightmap_tex, lm_uv);
			v_baked_shadow = mix(0.45, 1.0, lm.a);
			if (emission_enabled) {
				float height_atten = smoothstep(18.0, 0.0, max(world_pos.y, 0.0));
				float canal_atten = mix(1.0, 0.45, stone_moss);
				final_emission += lm.rgb * final_albedo * (baked_light_strength * height_atten * canal_atten);
			}
		}
	} else if (material_mode == 1) {
		// Mode 1: Physically recessed nocturnal glass windows
		vec2 pane_id = floor(vec2(puv.x * 0.65, world_pos.y * 0.55));
		vec2 pane_uv = fract(vec2(puv.x * 0.65, world_pos.y * 0.55));
		float lit_roll = hash21(pane_id + vec2(floor(world_pos.x * 0.12), floor(world_pos.z * 0.12)));

		float frame_dist = min(min(pane_uv.x, 1.0 - pane_uv.x), min(pane_uv.y, 1.0 - pane_uv.y));
		float mullion_mask = 1.0 - smoothstep(0.04, 0.09, frame_dist);

		vec3 dark_glass = vec3(0.043, 0.071, 0.114);
		vec3 warm_win = mix(vec3(1.0, 0.62, 0.24), vec3(1.0, 0.88, 0.66), fract(lit_roll * 7.3));
		vec3 cyan_win = vec3(0.16, 0.88, 1.0);

		float is_lit = step(0.84, lit_roll);
		float is_cyan = step(0.975, lit_roll);
		vec3 lit_col = mix(warm_win, cyan_win, is_cyan);
		float interior_grad = 0.65 + 0.35 * (1.0 - pane_uv.y);

		final_albedo = mix(dark_glass, lit_col * 0.45, is_lit * (1.0 - mullion_mask));
		final_albedo = mix(final_albedo, ink_color, mullion_mask * 0.85);
		final_roughness = mix(0.18, 0.45, mullion_mask);
		final_specular = mix(0.78, 0.20, mullion_mask);

		if (emission_enabled) {
			final_emission = lit_col * is_lit * (1.0 - mullion_mask) * interior_grad * window_emission_strength;
		}
	} else {
		// Mode 2: Emissive Neo Cyberpunk neon signage
		float scan = 0.88 + 0.12 * sin(world_pos.y * 18.0 + TIME * 2.5);
		final_albedo = v_color.rgb * 0.55;
		final_roughness = 0.25;
		final_specular = 0.65;
		if (emission_enabled) {
			final_emission = v_color.rgb * scan * neon_emission_strength;
		}
	}

	v_spec_amount = final_specular;

	ALBEDO = final_albedo;
	EMISSION = final_emission;
	ROUGHNESS = final_roughness;
	SPECULAR = final_specular;
}

void light() {
	if (material_mode != 2) {
		vec3 ln = normalize(v_bump_normal);
		float ndotl = max(dot(ln, LIGHT), 0.0);
		float lit = ndotl * ATTENUATION * v_baked_shadow;
		float cel = (smoothstep(0.02, 0.16, lit) * 0.45 + smoothstep(0.32, 0.68, lit) * 0.55) * smoothstep(0.0, 0.04, ATTENUATION);

		// Neo Cyberpunk pen-and-ink cross-hatching in shaded regions
		vec2 hp = triplanar_uv(world_pos, world_normal) * 2.6;
		float hatch1 = step(0.72, fract((hp.x + hp.y) * 0.62));
		float hatch2 = step(0.78, fract((hp.x - hp.y) * 0.62));
		float shadow_zone = 1.0 - smoothstep(0.06, 0.38, lit);
		float hatch_darken = 1.0 - shadow_zone * (hatch1 * 0.36 + hatch2 * 0.24);

		DIFFUSE_LIGHT += LIGHT_COLOR * (cel * 0.31831) * hatch_darken;

		vec3 h = normalize(LIGHT + VIEW);
		float ndoth = max(dot(ln, h), 0.0);
		float shininess = mix(8.0, 96.0, 1.0 - ROUGHNESS);
		float spec = pow(ndoth, shininess) * v_spec_amount * ATTENUATION * step(0.01, ndotl);
		SPECULAR_LIGHT += LIGHT_COLOR * spec * 0.42;
	}
}
