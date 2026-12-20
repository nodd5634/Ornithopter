shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;

void fragment() {
	float r = abs(UV.x * 2. - 1.);
	float age = UV.y;
	vec2 pattern = vec2(age * 2.1 - TIME * .77, UV.x * .21 + .08 * TIME);
	float turbulence = texture(grain, pattern).g;
	float center = exp(-12.0 * r * r);
	float fringe = (1. - smoothstep(.0, .99, r)) * turbulence;
	float fade = (1.-smoothstep(.07, 1., age))*smoothstep(0.,.065,age);
	ALBEDO = mix(vec3(.84,.64,.42),vec3(.98,.97,.87),COLOR.b);
	ALPHA = COLOR.a * fade * (.26 * center + .51 * fringe) * (1. - smoothstep(.0,.3,age) * .27);
}
