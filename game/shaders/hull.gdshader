shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D surface_noise : filter_linear_mipmap, repeat_enable;
uniform float reactor = .5;
uniform float distress = 0.;
uniform float pulse = 0.;
uniform float weathering = 1.0;
instance uniform float flex = .0;
instance uniform float spar_length = .0;
uniform vec3 solar_dir = vec3(-.6,.38,-.67);
uniform float solar_power = 1.;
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
	// Woven composite, inspection strips and a satin leading edge. Fade the
	// narrow bands with distance instead of flickering at grazing angles.
	if (spar_length > 1. && abs(p.x)>1.9 && abs(n.y)>.57 && UV.x>0.) {
		float t=abs(p.x)/spar_length;
		float chord=p.z-.72*t*t*t+.17*t;
		float grooves=abs(fract(abs(p.x)*1.32)-.5);
		float aa=max(.018,fwidth(grooves)*.73);
		float panel=1.-smoothstep(.013,.013+aa,grooves);
		float weave=texture(surface_noise,vec2(p.x*.22,p.z*2.6)).r;
		paint*=.89+.25*weave-.22*panel*clamp(.1/aa,0.,1.);
		roughness+=.08*panel+.088*(weave-.47);
		float inset=max(abs(chord+.122)-.018,abs(t-.558)-.23);
		float stripe=1.-smoothstep(.0,max(.004,fwidth(inset)),inset);
		paint=mix(paint,vec3(.314,.188,.081),stripe*.65);
	}
	ALBEDO = paint;
	METALLIC = metal*(1.-.45*patina);
	ROUGHNESS = clamp(roughness + .097*mask+.119*patina-.081*marks+.086*(scratch.b-.45),.07,1.);
	SPECULAR = .55;
	if (roughness < .18) {
		vec3 reflection = (INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
		float rim = pow(1.-max(0.,dot(VIEW,NORMAL)),2.4);
		vec3 world_r = normalize(reflection);
		vec4 hills = texture(surface_noise, world_r.xz * vec2(1.04,.72)+world_r.y*.33);
		float horizon = .045+.166*(hills.b-.48)+.025*sin(world_r.z*32.);
		float line = smoothstep(horizon-.013,horizon+.016,world_r.y);
		float cloud = texture(surface_noise,world_r.xz/(abs(world_r.y)+.28)*.44).b;
		vec3 sky = mix(vec3(.31,.34,.35),vec3(.045,.127,.19),smoothstep(.0,.69,world_r.y));
		sky += smoothstep(.47,.71,cloud)*.096;
		vec3 land = mix(vec3(.067,.038,.018),vec3(.38,.207,.094),.13+hills.g*.86);
		vec3 reflected = mix(land,sky,line);
		float scatter=pow(max(.0,dot(solar_dir,world_r)),48.);
		reflected += vec3(1.,.73,.43)*scatter*1.21;
		float fres = .18+.56*rim;
		EMISSION = reflected*fres*solar_power;
		ALBEDO = mix(paint,vec3(.012,.036,.05),.58)*(.9+.13*stains.b);
		METALLIC = .56;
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
