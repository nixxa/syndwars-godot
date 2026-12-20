shader_type spatial;
render_mode cull_back;

uniform sampler2D splat_tex : filter_linear, repeat_disable;
uniform sampler2D city_lightmap_tex : filter_linear, repeat_disable;
uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D concrete_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_surface_textures = false;
uniform bool has_city_lightmap = false;
uniform float baked_light_strength = 1.25;
uniform bool emission_enabled = true;
uniform float world_size_m = 512.0;

uniform vec3 asphalt_color : source_color = vec3(0.19, 0.22, 0.27);
uniform vec3 puddle_color : source_color = vec3(0.13, 0.17, 0.23);
uniform vec3 concrete_color_a : source_color = vec3(0.36, 0.40, 0.45);
uniform vec3 concrete_color_b : source_color = vec3(0.47, 0.51, 0.57);
uniform vec3 water_color : source_color = vec3(0.024, 0.044, 0.068);
uniform vec3 water_highlight_color : source_color = vec3(0.157, 0.878, 1.000);
uniform vec3 foliage_color : source_color = vec3(0.16, 0.24, 0.20);
uniform vec3 ink_color : source_color = vec3(0.020, 0.028, 0.044);

varying vec3 world_pos;
varying vec3 v_world_normal;
varying vec3 v_bump_normal;
varying float v_spec_amount;
varying float v_baked_shadow;
varying float v_crater_scorch;
varying float v_puddle_mask;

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
	float v = 0.0;
	v += 0.65 * value_noise(p);
	v += 0.35 * value_noise(p * 2.13 + vec2(17.1, 31.7));
	return v;
}

float canal_moss_height(vec2 wall_uv, float world_y) {
	float cluster = fbm2(vec2(wall_uv.x * 0.15, 1.7));
	float vine_tongue = fbm2(vec2(wall_uv.x * 0.58, 2.3)) * 0.65 + value_noise(vec2(wall_uv.x * 2.1, 5.1)) * 0.35;
	float drop_reach = mix(0.25, 2.45, smoothstep(0.30, 0.78, cluster)) * (0.45 + 0.85 * vine_tongue);
	float dist_below_top = max(0.0, -world_y);
	float top_mask = 1.0 - smoothstep(max(0.08, drop_reach - 0.60), drop_reach, dist_below_top);
	float frond = fbm2(wall_uv * 2.2) * 0.55 + value_noise(wall_uv * 7.8) * 0.30 + value_noise(wall_uv * 16.0) * 0.15;
	return clamp(top_mask * smoothstep(0.28, 0.64, frond) * smoothstep(0.26, 0.52, cluster), 0.0, 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_crater_scorch = clamp(1.0 - COLOR.r, 0.0, 1.0);
}

void fragment() {
	v_bump_normal = NORMAL;
	vec4 splat = texture(splat_tex, clamp(UV, vec2(0.001), vec2(0.999)));
	float w_sum = splat.r + splat.g + splat.b + splat.a;
	if (w_sum > 0.001) {
		splat /= w_sum;
	} else {
		splat = vec4(0.0, 0.0, 1.0, 0.0);
	}

	float w_water = splat.r;
	float w_asphalt = splat.g;
	float w_concrete = splat.b;
	float w_foliage = splat.a;

	vec2 wp = world_pos.xz;
	float wash_macro = fbm2(wp * 0.09);
	float wash_micro = fbm2(wp * 0.65 + vec2(5.2, 11.4));
	float paper_grain = (hash21(floor(wp * 10.0)) - 0.5) * 0.04;

	// 1. Wet Asphalt with marker washes, puddles and sketchy rain reflections
	float puddle_noise = fbm2(wp * 0.12 + vec2(4.0, 9.0)) * 0.72 + fbm2(wp * 0.32 + vec2(17.3, 2.1)) * 0.28;
	float puddle_mask = smoothstep(0.55, 0.63, puddle_noise);
	float puddle_rim = smoothstep(0.51, 0.56, puddle_noise) * (1.0 - puddle_mask);
	vec3 asphalt_col = mix(asphalt_color * (0.85 + 0.30 * wash_macro), puddle_color, puddle_mask);
	asphalt_col += vec3(0.015, 0.022, 0.032) * (wash_micro - 0.5);
	if (has_surface_textures) {
		vec3 asp_sample = texture(asphalt_tex, wp * 0.085).rgb;
		asphalt_col = mix(asphalt_col, asp_sample * mix(1.05, 0.72, puddle_mask), 0.78);
	}
	asphalt_col *= mix(1.0, 0.76, puddle_rim);

	// Curb / road-edge hint near asphalt-concrete boundary
	float curb_band = smoothstep(0.18, 0.45, w_asphalt) * smoothstep(0.18, 0.45, w_concrete);
	float curb_ink = smoothstep(0.55, 0.92, curb_band * 2.4);
	asphalt_col = mix(asphalt_col, ink_color, curb_ink * 0.85);

	// 2. Concrete slabs with hand-inked seams and procedural cracks
	vec2 slab_uv = fract(wp * 0.5); // 2.0m slabs
	vec2 slab_id = floor(wp * 0.5);
	float slab_tone = hash21(slab_id);
	vec3 concrete_base = mix(concrete_color_a, concrete_color_b, slab_tone * 0.65 + wash_macro * 0.35);
	concrete_base *= (0.90 + 0.20 * wash_micro);

	float seam_dist = min(min(slab_uv.x, 1.0 - slab_uv.x), min(slab_uv.y, 1.0 - slab_uv.y));
	float seam_ink = 1.0 - smoothstep(0.012, 0.045, seam_dist);

	float crack_field = abs(fbm2(wp * 0.55 + vec2(19.3, 7.1)) - 0.5);
	float crack_ink = (1.0 - smoothstep(0.008, 0.028, crack_field)) * step(0.45, slab_tone);
	vec3 concrete_col = mix(concrete_base, ink_color, clamp(seam_ink * 0.78 + crack_ink * 0.65, 0.0, 0.88));
	if (has_surface_textures) {
		vec3 conc_sample = texture(concrete_tex, wp * 0.125).rgb;
		concrete_col = mix(concrete_col, conc_sample * (0.92 + 0.16 * wash_macro), 0.80);
	}

	// 3. Foliage / nocturnal park turf with sketchy grass strokes
	float grass_stroke = step(0.62, value_noise(vec2(wp.x * 2.6 + wp.y * 1.4, wp.y * 0.7)));
	vec3 foliage_col = foliage_color * (0.82 + 0.36 * wash_macro);
	foliage_col = mix(foliage_col, foliage_col * 1.28, grass_stroke * 0.45);
	foliage_col = mix(foliage_col, ink_color, (1.0 - grass_stroke) * 0.22);

	// 4. Stylized Canal Water with smooth directional wave lines and dark slate-navy depth
	vec2 water_uv = wp * 0.32 + vec2(TIME * 0.10, TIME * 0.06);
	float wave_a = fbm2(vec2(water_uv.x * 1.3 + water_uv.y * 0.7, water_uv.y * 2.8));
	float wave_crest = 1.0 - smoothstep(0.015, 0.065, abs(fract(wave_a * 2.4 + wp.y * 0.14) - 0.5));
	float wave_glint = smoothstep(0.68, 0.86, wave_a) * smoothstep(0.25, 0.75, sin(wp.x * 0.9 + wp.y * 0.5 + TIME * 1.1));

	vec3 water_col = mix(water_color * 0.70, water_color * 1.25, wave_a);
	water_col = mix(water_col, ink_color * 0.75, wave_crest * 0.65);
	water_col = mix(water_col, vec3(0.14, 0.24, 0.32), wave_glint * 0.18);

	// Hand-inked shoreline contour around water/land boundary
	float shore_ink = smoothstep(0.28, 0.48, w_water) * (1.0 - smoothstep(0.52, 0.74, w_water));

	// Combine categories smoothly
	vec3 final_albedo = asphalt_col * w_asphalt
		+ concrete_col * w_concrete
		+ foliage_col * w_foliage
		+ water_col * w_water;

	final_albedo = mix(final_albedo, ink_color, clamp(shore_ink * 1.6, 0.0, 0.82));
	final_albedo = clamp(final_albedo + vec3(paper_grain * (1.0 - w_water)), vec3(0.01), vec3(1.0));

	float final_roughness = mix(0.62, 0.08, puddle_mask) * w_asphalt
		+ 0.82 * w_concrete
		+ 0.90 * w_foliage
		+ 0.10 * w_water;

	float final_specular = mix(0.38, 0.96, puddle_mask) * w_asphalt
		+ 0.24 * w_concrete
		+ 0.12 * w_foliage
		+ 0.90 * w_water;

	// Vertical concrete canal walls with procedural bump-mapped cascading moss, runoff & tide algae
	float wall_mask = 1.0 - smoothstep(0.25, 0.58, abs(v_world_normal.y));
	if (wall_mask > 0.001) {
		vec2 wall_uv = vec2(world_pos.x + world_pos.z, world_pos.y);
		float wall_macro = fbm2(wall_uv * 0.24);
		float slab_x = wall_uv.x * 0.5;
		float seam_v = 1.0 - smoothstep(0.014, 0.050, abs(fract(slab_x) - 0.5));
		float vertical_streak = value_noise(vec2(wall_uv.x * 2.6, wall_uv.y * 0.20)) * 0.65
			+ value_noise(vec2(wall_uv.x * 6.2, wall_uv.y * 0.14)) * 0.35;

		vec3 wall_col = mix(concrete_color_a * 0.56, concrete_color_b * 0.50, wall_macro);
		if (has_surface_textures) {
			vec3 w_tex = texture(concrete_tex, wall_uv * 0.18).rgb;
			wall_col = mix(wall_col, w_tex * (0.54 + 0.16 * wall_macro), 0.72);
		}
		wall_col *= (0.72 + 0.36 * vertical_streak);
		wall_col = mix(wall_col, ink_color, clamp(seam_v * 0.55, 0.0, 0.78));

		float cluster = fbm2(vec2(wall_uv.x * 0.15, 1.7));
		float vine_tongue = fbm2(vec2(wall_uv.x * 0.58, 2.3)) * 0.65 + value_noise(vec2(wall_uv.x * 2.1, 5.1)) * 0.35;
		float drop_reach = mix(0.25, 2.45, smoothstep(0.30, 0.78, cluster)) * (0.45 + 0.85 * vine_tongue);
		float dist_below_top = max(0.0, -world_pos.y);

		float h_c = canal_moss_height(wall_uv, world_pos.y);
		if (h_c > 0.01) {
			float eps = 0.045;
			float h_x = canal_moss_height(wall_uv + vec2(eps, 0.0), world_pos.y)
				- canal_moss_height(wall_uv - vec2(eps, 0.0), world_pos.y);
			float h_y = canal_moss_height(wall_uv + vec2(0.0, eps), world_pos.y + eps)
				- canal_moss_height(wall_uv - vec2(0.0, eps), world_pos.y - eps);
			vec3 wall_t = cross(vec3(0.0, 1.0, 0.0), v_world_normal);
			if (length(wall_t) > 0.001) {
				wall_t = normalize(wall_t);
			}
			vec3 wall_b = vec3(0.0, 1.0, 0.0);
			vec3 bump_w = (-wall_t * h_x - wall_b * h_y) * (3.6 * wall_mask);
			v_bump_normal = normalize(NORMAL + (VIEW_MATRIX * vec4(bump_w, 0.0)).xyz);
		}

		float runoff_reach = drop_reach + 2.8;
		float runoff = (1.0 - smoothstep(max(0.2, drop_reach - 0.3), runoff_reach, dist_below_top))
			* smoothstep(0.36, 0.66, cluster)
			* (0.40 + 0.60 * vertical_streak);
		float tide_algae = (1.0 - smoothstep(-6.7, -5.0, world_pos.y))
			* (0.45 + 0.55 * fbm2(wall_uv * 1.45));

		wall_col = mix(wall_col, wall_col * 0.52, clamp(runoff * 0.80, 0.0, 0.84));
		vec3 moss_dark = vec3(0.022, 0.042, 0.018);
		vec3 moss_mid = vec3(0.052, 0.094, 0.034);
		vec3 moss_tip = vec3(0.096, 0.146, 0.052);
		float moss_micro = value_noise(wall_uv * 9.5);
		vec3 moss_col = mix(moss_dark, mix(moss_mid, moss_tip, smoothstep(0.35, 0.85, h_c * 0.7 + moss_micro * 0.3)), clamp(h_c * 1.35, 0.0, 1.0));
		moss_col *= (0.72 + 0.38 * h_c);
		float moss_mask = smoothstep(0.02, 0.35, h_c);
		float moss_edge_ink = smoothstep(0.04, 0.22, h_c) * (1.0 - smoothstep(0.30, 0.65, h_c));

		wall_col = mix(wall_col, moss_col, clamp(moss_mask * 0.94, 0.0, 0.95));
		wall_col = mix(wall_col, ink_color, moss_edge_ink * 0.26);
		wall_col = mix(wall_col, vec3(0.026, 0.052, 0.024), clamp(tide_algae * 0.82, 0.0, 0.85));

		float wall_rough = mix(mix(0.86, 0.44, clamp(tide_algae, 0.0, 1.0)), 0.95, moss_mask);
		float wall_spec = mix(0.16, 0.06, moss_mask);

		final_albedo = mix(final_albedo, wall_col, wall_mask);
		final_roughness = mix(final_roughness, wall_rough, wall_mask);
		final_specular = mix(final_specular, wall_spec, wall_mask);
	}

	vec3 final_emission = vec3(0.0);
	if (emission_enabled) {
		final_emission += vec3(0.10, 0.28, 0.36) * (wave_glint * 0.12) * w_water * (1.0 - wall_mask);
	}

	v_puddle_mask = (puddle_mask * w_asphalt + w_water * 0.85) * (1.0 - wall_mask);

	if (v_crater_scorch > 0.001) {
		float soot_mix = smoothstep(0.04, 0.78, v_crater_scorch) * (0.78 + 0.22 * wash_micro);
		vec3 soot_col = vec3(0.032, 0.035, 0.042) * (0.85 + 0.30 * wash_micro);
		final_albedo = mix(final_albedo, soot_col, clamp(soot_mix, 0.0, 0.94));
		final_roughness = mix(final_roughness, 0.95, clamp(soot_mix, 0.0, 1.0));
		final_specular = mix(final_specular, 0.06, clamp(soot_mix, 0.0, 1.0));
		if (emission_enabled) {
			float rim_ember = smoothstep(0.18, 0.45, v_crater_scorch) * (1.0 - smoothstep(0.55, 0.85, v_crater_scorch));
			final_emission += vec3(0.32, 0.10, 0.03) * rim_ember;
		}
	}

	v_baked_shadow = 1.0;
	if (has_city_lightmap) {
		vec4 lm = texture(city_lightmap_tex, clamp(UV, vec2(0.004), vec2(0.996)));
		v_baked_shadow = lm.a * mix(1.0, 0.65, wall_mask);
		if (emission_enabled) {
			float lm_wall_atten = mix(1.0, 0.28, wall_mask);
			final_emission += lm.rgb * final_albedo * (baked_light_strength * lm_wall_atten);
			vec2 refl_uv = clamp(
				UV + vec2(sin(wp.y * 1.4 + TIME * 1.8), cos(wp.x * 1.3 - TIME * 1.5)) * 0.0025 * v_puddle_mask,
				vec2(0.004),
				vec2(0.996)
			);
			vec3 lm_refl = texture(city_lightmap_tex, refl_uv).rgb;
			final_emission += clamp(lm_refl * (puddle_mask * w_asphalt * 0.68 + w_water * 0.14), vec3(0.0), vec3(1.25));
		}
	}

	v_spec_amount = clamp(final_specular, 0.0, 1.0);

	ALBEDO = final_albedo;
	EMISSION = final_emission;
	ROUGHNESS = clamp(final_roughness, 0.08, 0.98);
	SPECULAR = clamp(final_specular, 0.0, 1.0);
}

void light() {
	vec3 ln = normalize(v_bump_normal);
	float ndotl = max(dot(ln, LIGHT), 0.0);
	float lit = ndotl * ATTENUATION * v_baked_shadow;
	float cel = (smoothstep(0.02, 0.16, lit) * 0.45 + smoothstep(0.32, 0.68, lit) * 0.55) * smoothstep(0.0, 0.04, ATTENUATION);

	// Neo Cyberpunk diagonal ink cross-hatching in shadowed areas
	vec2 hatch_coord = world_pos.xz * 2.4;
	float hatch1 = step(0.74, fract((hatch_coord.x + hatch_coord.y) * 0.65));
	float hatch2 = step(0.80, fract((hatch_coord.x - hatch_coord.y) * 0.65));
	float shadow_zone = 1.0 - smoothstep(0.05, 0.38, lit);
	float hatch_darken = 1.0 - shadow_zone * (hatch1 * 0.35 + hatch2 * 0.22);

	DIFFUSE_LIGHT += LIGHT_COLOR * (cel * 0.31831) * hatch_darken;

	vec3 h = normalize(LIGHT + VIEW);
	float ndoth = max(dot(ln, h), 0.0);
	float shininess = mix(8.0, 96.0, 1.0 - ROUGHNESS);
	float spec_base = pow(ndoth, shininess);
	vec3 h_stretch = normalize(LIGHT + VIEW * vec3(1.0, 0.55, 1.0));
	float spec_stretch = pow(max(dot(NORMAL, h_stretch), 0.0), mix(14.0, 48.0, 1.0 - ROUGHNESS));
	float spec = mix(spec_base, max(spec_base, spec_stretch), v_puddle_mask) * v_spec_amount * ATTENUATION * step(0.01, ndotl);
	SPECULAR_LIGHT += LIGHT_COLOR * spec * mix(0.30, 1.35, v_puddle_mask);
}
