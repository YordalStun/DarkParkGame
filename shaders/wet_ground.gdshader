shader_type spatial;
// Asphalt / concrete / grass that gets wet: darker and glossier, with puddles that mirror the
// sky and the lamps and show expanding raindrop ripples. Nothing here gives off light of its
// own: the ground is only ever as bright as what shines on it or is reflected in it.

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief_tex : filter_nearest_mipmap_anisotropic, repeat_enable;   // the texture's _n.png (bumps, roughness in blue)
uniform float relief = 1.0;            // how bumpy (0 = flat)
uniform vec3 tint : source_color = vec3(1.0);
uniform float tex_scale = 0.25;        // texture repeats per metre
uniform float puddle_amount = 0.5;     // 0 = none, 1 = lots
uniform float puddle_scale = 0.12;
uniform float dry_roughness = 0.9;

// Puddles that are always there (since the flood), placed by puddles.gd: x, z, radius, 1 = in use.
uniform vec4 spots[8];
// Ripples from feet and tyres: x, z, when it started (seconds, `now`'s clock), strength.
uniform vec4 splashes[16];
uniform float now = 0.0;

global uniform float rain_amount;
global uniform float wetness;

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

// Ripple rings from raindrops on standing water. Returns a 2D normal offset.
vec2 ripples(vec2 p, float t, float density) {
	vec2 acc = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p * (3.0 + float(layer) * 1.7) + float(layer) * 7.3;
		vec2 id = floor(q);
		vec2 f = fract(q);
		float rnd = hash(id + float(layer) * 13.1);
		if (rnd > density) continue;
		vec2 c = vec2(hash(id + 1.7), hash(id + 3.9)) * 0.6 + 0.2;
		float life = fract(t * (0.9 + rnd * 0.6) + rnd * 7.0);
		vec2 d = f - c;
		float dist = length(d);
		float radius = life * 0.45;
		float ring = sin(clamp((dist - radius) * 40.0, -3.1416, 3.1416)) * (1.0 - life) * smoothstep(0.08, 0.0, abs(dist - radius));
		acc += normalize(d + 0.0001) * ring;
	}
	return acc;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	// Two copies of the texture, swapped over in big soft patches, so the repeat doesn't show.
	vec2 uv1 = p * tex_scale;
	vec2 uv2 = p.yx * tex_scale * 0.87 + vec2(0.37, 0.61);
	float swap = smoothstep(0.42, 0.58, noise(p * tex_scale * 0.9 + 11.0));
	vec3 base = mix(texture(albedo_tex, uv1).rgb, texture(albedo_tex, uv2).rgb, swap) * tint;
	vec3 r1 = texture(relief_tex, uv1).rgb;
	vec3 r2 = texture(relief_tex, uv2).rgb;
	// Red/green are the slope along the picture (green points up it); uv2 has x and z changed over.
	vec2 bump = mix((r1.rg * 2.0 - 1.0) * vec2(1.0, -1.0), (r2.gr * 2.0 - 1.0) * vec2(-1.0, 1.0), swap) * relief;
	float coarse = mix(r1.b, r2.b, swap) - 0.75;
	float wet = clamp(wetness, 0.0, 1.0);

	// Rain lies in the dips: about a tenth of the tarmac is standing water, more of it is just damp.
	float pn = fbm(p * puddle_scale) + fbm(p * puddle_scale * 4.0) * 0.25 + coarse * 0.05;
	float level = 0.88 - puddle_amount * 0.18;
	float some = step(0.01, puddle_amount);
	float puddle = smoothstep(level, level + 0.035, pn) * wet * some;
	float damp = smoothstep(level - 0.22, level, pn) * wet * some;

	// The big puddles: ragged edges, still there (smaller) when it's dry.
	float spot = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 s = spots[i];
		if (s.w < 0.5) continue;
		float d = length(p - s.xy);
		float edge = s.z * (0.78 + 0.45 * fbm(p * 0.9 + s.xy * 3.1)) * mix(0.75, 1.0, wet);
		spot = max(spot, smoothstep(edge, edge - 0.18, d));
	}
	puddle = max(puddle, spot);
	damp = max(damp, smoothstep(0.0, 0.6, spot));

	ALBEDO = base * mix(1.0, mix(0.62, 0.5, damp), wet) * mix(1.0, 0.4, puddle);
	ROUGHNESS = clamp(dry_roughness + coarse, 0.1, 1.0);
	ROUGHNESS = mix(ROUGHNESS, clamp(mix(0.5, 0.3, damp) + coarse * 0.6, 0.12, 1.0), wet);
	ROUGHNESS = mix(ROUGHNESS, 0.03, puddle);
	SPECULAR = 0.5;

	// Ripples on the puddles while it rains, and little splashes on the wet ground between them.
	vec2 rip = ripples(p, TIME, 0.25 + rain_amount * 0.7) * mix(0.25 * wet * some, 0.8, puddle) * clamp(rain_amount * 1.5, 0.0, 1.0);
	// Rings spreading out from where someone (or a car) went through.
	for (int i = 0; i < 16; i++) {
		vec4 s = splashes[i];
		float age = now - s.z;
		if (s.w <= 0.0 || age < 0.0 || age > 2.4) continue;
		vec2 dv = p - s.xy;
		float d = length(dv);
		float fade = (1.0 - age / 2.4) * s.w;
		for (int k = 0; k < 3; k++) {
			float r = age * (0.85 - float(k) * 0.22);
			float ring = sin(clamp((d - r) * 30.0, -3.1416, 3.1416)) * smoothstep(0.16, 0.0, abs(d - r));
			rip += normalize(dv + 0.0001) * ring * fade * (1.0 - float(k) * 0.3) * spot * 1.6;
		}
	}
	vec2 slope = rip * 0.6 + bump * (1.0 - puddle) * mix(1.0, 0.7, damp);
	vec3 n_world = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
}
