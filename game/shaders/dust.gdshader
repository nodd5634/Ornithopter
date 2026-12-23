shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
// Airborne sand takes the light and haze of the hour like the ground it left.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_dir = vec3(0.,1.,0.);
uniform vec3 sun_light = vec3(1.);
uniform vec3 sky_light = vec3(.5);
varying vec4 packet;
varying float front;
varying float radius;
varying vec2 toward;
varying float ahead;
void vertex(){
	packet=INSTANCE_CUSTOM;
	vec3 origin=MODEL_MATRIX[3].xyz;
	vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	vec3 eye=(VIEW_MATRIX*vec4(origin,1.)).xyz;
	vec2 canvas=VERTEX.xy*size.xy;
	float a=packet.y;
	mat2 turn=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	vec3 sun=(VIEW_MATRIX*vec4(sun_dir,0.)).xyz;
	toward=(transpose(turn)*sun.xy)*vec2(1.,-1.);
	ahead=max(0.,dot(normalize(eye),sun));
	radius=max(size.x,size.y)*.5;
	front=-eye.z;
	POSITION=PROJECTION_MATRIX*vec4(eye.xy+turn*canvas,eye.z,1.);
}
void fragment(){
	vec2 uv=UV-.5;
	float d=length(uv)*2.;
	if(d>1.0){discard;}
	float opacity=packet.x;
	float kind=floor(packet.z);
	float age=fract(packet.z);
	vec3 light=COLOR.rgb;
	float a=0.;
	float near=smoothstep(.45,1.36,front);
	if(kind<.5){
		// The cloud boils as it ages, then breaks into wisps instead of fading as one disc.
		vec2 seed=vec2(packet.w*.275,packet.w*1.72);
		vec2 swirl=vec2(.05,-.09)*age;
		float n=texture(grain,uv*.36+seed+swirl).b;
		float m=texture(grain,uv*1.25-seed+n*.16-swirl*2.4).b;
		float body=n*.62+m*.38-.5+(1.-d)*.86;
		float limit=mix(.06,.5,age);
		a=smoothstep(limit,limit+.72,body)*(1.-smoothstep(.5,1.,d));
		vec2 q=uv+toward*.17;
		float shield=texture(grain,q*.36+seed+swirl).b*.62+m*.38-.5+(1.-min(1.,length(q)*2.))*.86;
		float lit=clamp(.5+(body-shield)*1.25,0.,1.);
		light*=sky_light+sun_light*(.1+.44*lit+.4*pow(ahead,7.)*(1.-a*.6));
		near=smoothstep(.12,1.1,front/max(1.,radius));
	}else if(kind<1.5){
		vec2 drift=vec2(packet.w*.275,packet.w*1.72);
		float n=texture(grain,uv*.384+drift).b;
		float detail=texture(grain,uv*1.78-drift+n*.112).b;
		float noise=n*.62+detail*.38;
		float density=1.-smoothstep(.18,.92,d+(noise-.48)*.81);
		a=density*clamp(1.55-1.27*noise,.0,1.);
		float hot=smoothstep(.08,.82,opacity*.54+.52*(1.-d)+.46*(.58-noise));
		light=mix(vec3(.25,.037,.012),vec3(4.55,1.15,.085),hot);
		light+=vec3(4.,3.6,1.96)*smoothstep(.81,.98,hot);
		a*=1.38;
	}else if(kind<2.5){
		a=1.-smoothstep(.0,.97,d);
		light*=4.+(1.-d)*3.;
	}else if(kind<3.5){
		a=pow(max(0.,1.-d),2.);
		light*=2.96;
	}else{
		a=(1.-smoothstep(.2,1.,d))*.82;
		light*=sky_light+sun_light*.4;
	}
	float depth=texture(depth_map,SCREEN_UV).r;
	vec4 sample_pos=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
	float separation=(-sample_pos.z/sample_pos.w)-front;
	float soft=clamp(separation/max(.036,radius*.45),.0,1.);
	ALBEDO=light;
	ALPHA=clamp(opacity*a*soft,.0,.99)*near;
}
