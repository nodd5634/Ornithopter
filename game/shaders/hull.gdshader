shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D surface_noise : filter_linear_mipmap, repeat_enable;
uniform float reactor = .5;
uniform float distress = 0.;
uniform float pulse = 0.;
uniform float weathering = 1.0;
varying vec3 p;
varying vec3 n;

void vertex(){
	p = VERTEX;
	n = NORMAL;
}

void fragment(){
	vec2 uv = vec2(p.z*.66+p.y*.47,p.x*.52+p.y*.75);
	vec4 stains = texture(surface_noise,uv*.53);
	vec4 grain = texture(surface_noise,uv*4.3);
	vec3 paint = pow(max(COLOR.rgb,vec3(0.)),vec3(2.2));
	float metal = clamp(UV.x,0.,1.);
	float roughness = UV.y;
	float mask = smoothstep(.16,.42,roughness)*weathering;
	float patina = smoothstep(.44,.8,stains.b+.18*(grain.a-.5))*mask;
	float marks = smoothstep(.56,.88,grain.g*.60+stains.g*.4)*mask;
	paint *= 1.+.26*mask*(stains.g-.5)+.08*mask*(grain.a-.5);
	paint = mix(paint,vec3(.35,.235,.135),.22*patina*max(.11,n.y));
	paint = mix(paint,vec3(.5,.45,.39),.17*marks);
	paint *= (1.-distress*.42*stains.b);
	ALBEDO = paint;
	METALLIC = metal*(1.-.45*patina);
	ROUGHNESS = clamp(roughness + .119*patina-.1*marks,.07,1.);
	SPECULAR = .55;
	if (UV.x<0.) {
		float brightness = UV.x < -6. ? (reactor*.88+.23) : 1.;
		EMISSION = paint*(-UV.x)*brightness;
	}
}
