shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D surface_noise : filter_linear_mipmap, repeat_enable;
uniform float reactor = .5;
uniform float distress = 0.;
uniform float pulse = 0.;
uniform float weathering = 1.0;
instance uniform float flex = .0;
varying vec3 p;
varying vec3 n;

void vertex(){
	VERTEX.y += VERTEX.x*VERTEX.x*flex;
	NORMAL.x -= 2.*VERTEX.x*flex*NORMAL.y;
	NORMAL = normalize(NORMAL);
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
	vec3 scratch = texture(surface_noise,uv*vec2(.61,2.9)).agb;
	float marks = smoothstep(.56,.88,grain.g*.60+stains.g*.4)*mask;
	paint *= 1.+.26*mask*(stains.g-.5)+.08*mask*(grain.a-.5);
	paint = mix(paint,vec3(.35,.235,.135),.27*patina*max(.11,n.y));
	paint *= 1.+mask*(.17*(scratch.g-.5)+.13*(grain.b-.5));
	paint = mix(paint,vec3(.5,.45,.39),.17*marks);
	paint *= (1.-distress*.42*stains.b);
	ALBEDO = paint;
	METALLIC = metal*(1.-.45*patina);
	ROUGHNESS = clamp(roughness + .097*mask+.119*patina-.081*marks+.086*(scratch.b-.45),.07,1.);
	SPECULAR = .55;
	if (roughness < .18) {
		vec3 reflection = (INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
		float rim = pow(1.-max(0.,dot(VIEW,NORMAL)),2.4);
		float line = smoothstep(-.056,.062,reflection.y+.062*sin(reflection.x*13.));
		vec3 reflected = mix(vec3(.28,.16,.065),vec3(.052,.127,.169),line);
		float fres = .15+.6*rim;
		EMISSION = reflected*fres;
		ALBEDO = mix(paint,vec3(.015,.074,.11),.37);
		METALLIC = .68;
		CLEARCOAT = .96;
		CLEARCOAT_ROUGHNESS = .13;
	} else {
		NORMAL = normalize(NORMAL+vec3(scratch.gb-.5,grain.b-.5)*.038*mask);
	}
	if (UV.x<0.) {
		float brightness = UV.x < -6. ? (reactor*.88+.23) : 1.;
		if (UV.x< -10.) { brightness = .04+.96*pow(abs(sin(TIME*2.65)),48.); }
		EMISSION = paint*(-UV.x)*brightness;
	}
}
