shader_type spatial;

// A painted planet surface that can be drained of colour: unowned planets are drawn grey
// (saturation low, a little darker) and get their colour back when someone claims them.
// Matches the StandardMaterial3D it replaces: albedo texture × tint, emission texture
// multiplied in (Godot's EMISSION_OP_MULTIPLY: emission colour white × texture × energy).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float emission_energy = 0.0;
uniform float roughness_value = 0.72;
uniform float metallic_value = 0.1;
uniform float saturation = 1.0;
uniform float brightness = 1.0;
// The light of the planet's glow (planet_atmosphere) on the globe's own edge.
uniform vec4 rim_color : source_color = vec4(0.0);
uniform float rim_strength = 0.0;
// A takeover (Planetoid._play_takeover): 0..1 while the new owner's colour floods across the
// planet from sweep_dir (world space, flat) and pushes the old owner's off; -1 when idle.
uniform float sweep = -1.0;
uniform vec3 sweep_dir = vec3(0.0, 1.0, 0.0);
uniform vec4 sweep_old : source_color = vec4(1.0);
uniform vec4 sweep_new : source_color = vec4(1.0);

vec3 desaturate(vec3 c, float s) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	return mix(vec3(l), c, s);
}

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb * albedo_color.rgb;
	ALBEDO = desaturate(a, saturation) * brightness;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	EMISSION = desaturate(texture(emission_tex, UV).rgb * emission_energy, saturation) * brightness;
	float limb = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	EMISSION += rim_color.rgb * rim_strength * pow(limb, 3.5);
	if (sweep >= 0.0) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float s = (1.0 - dot(wn, sweep_dir)) * 0.5; // 0 at the landing point, 1 opposite
		float front = sweep * 1.35 - 0.2;
		float mine = smoothstep(front + 0.05, front - 0.05, s);
		float fade = smoothstep(0.0, 0.08, sweep) * (1.0 - smoothstep(0.7, 1.0, sweep));
		vec3 tint = mix(sweep_old.rgb, sweep_new.rgb, mine);
		ALBEDO = mix(ALBEDO, tint, 0.55 * fade);
		EMISSION += tint * 0.7 * fade;
		float band = exp(-pow((s - front) / 0.04, 2.0));
		EMISSION += mix(sweep_new.rgb, vec3(1.0), 0.45) * band * 2.2 * fade;
	}
}
