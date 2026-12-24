shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grain : filter_linear_mipmap_anisotropic,repeat_enable;
uniform float daylight = .75;
instance uniform float approach=-1.;
varying vec3 p;
varying vec3 n;
void vertex(){p=VERTEX; n=NORMAL;}
void fragment(){
	vec2 uv = vec2(p.x+p.z*.21,p.z+p.y);
	if (abs(n.y)<.58) uv = vec2(p.x-p.z*.81,p.y);
	vec4 base = texture(grain,uv/13.);
	vec4 weathered = texture(grain,uv*vec2(.037,.015));
	vec3 color = pow(COLOR.rgb,vec3(2.2));
	float dust = smoothstep(.36,.83,base.b*.62+.42*weathered.b+base.g*.13);
	float direction = .12+.24*max(.0,n.y);
	vec3 finish = color;
	if(UV.x>=0.){
		finish *= .87+.16*base.a+.11*weathered.g;
		finish = mix(finish,vec3(.56,.295,.104),dust*direction*smoothstep(.23,.72,UV.y));
		vec2 tile = abs(fract(uv*.274)*2.-1.);
		float join = smoothstep(.982,.998,max(tile.x,tile.y))*(1.-smoothstep(55.,155.,length(VERTEX)));
		finish *= 1.-join*.34*smoothstep(.5,.72,UV.y);
	} else {
		float flash = UV.x< -9.?.052+.948*pow(.5+.5*sin(TIME*4.9),12.):1.;
		if (approach>=0.) {
			// March from the outer pair of lights toward the landing circle.
			float tick=fract(TIME*.83+approach);
			flash=.35+2.8*(1.-smoothstep(.079,.239,tick));
		}
		EMISSION = color*abs(UV.x)*flash*(1.+(1.-daylight)*.47);
	}
	ALBEDO = finish;
	ROUGHNESS = UV.y;
	METALLIC = max(0.,UV.x);
	NORMAL = normalize(NORMAL+vec3(base.bg-.5,base.a-.5)*.067);
}
