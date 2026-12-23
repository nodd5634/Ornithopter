shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform sampler2D grain : filter_linear_mipmap,repeat_enable;
// Body: one tube bent along the live centreline (xyz, radius). Head: rigid mesh.
uniform bool skinned = false;
uniform vec4 spine[35];
uniform vec3 side_axis = vec3(1.,0.,0.);
const int LAST = 34;
varying vec3 local;
varying float groove;
varying vec3 world_n;

vec4 bone(int i){ return spine[clamp(i,0,LAST)]; }
vec4 curve(float x){
	int i=int(floor(x));
	float f=fract(x);
	vec4 a=bone(i-1); vec4 b=bone(i); vec4 c=bone(i+1); vec4 d=bone(i+2);
	return .5*((2.*b)+(c-a)*f+(2.*a-5.*b+4.*c-d)*f*f+(3.*b-a-3.*c+d)*f*f*f);
}
// Overlapping hide: each ring swells, then tucks under the next. x height, y crease.
vec2 hide(float s, float a){
	float w=s+.16*sin(a*3.+s*.37)+.07*sin(a*8.-s*.9);
	float r=fract(w);
	float swell=smoothstep(0.,.3,r)*(1.-smoothstep(.72,1.,r)*.8);
	float fold=.5+.5*sin(s*.43+a*2.);
	return vec2(swell*.045+fold*.035,smoothstep(.0,.13,r)*(1.-smoothstep(.93,1.,r)*.7));
}
varying float ring_s;
varying float ring_a;
varying vec3 along_v;

void vertex(){
	if (skinned) {
		float x=VERTEX.z*float(LAST);
		float a=UV.x*6.2831853;
		vec4 c=curve(x);
		vec3 along=normalize(curve(x+.06).xyz-curve(x-.06).xyz+vec3(1e-5));
		vec3 side=normalize(side_axis-along*dot(side_axis,along));
		vec3 up=cross(along,side);
		vec3 radial=side*cos(a)+up*sin(a);
		ring_s=x*1.45;
		ring_a=a;
		along_v=along;
		VERTEX=c.xyz+radial*c.w*(1.+hide(ring_s,a).x);
		NORMAL=radial;
		local=vec3(cos(a)*3.1,sin(a)*3.1,x*.62);
	} else {
		local=VERTEX*3.1;
		groove=1.;
	}
	world_n=skinned ? NORMAL : normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
}
void fragment(){
	float crease=groove;
	vec3 wn=normalize(world_n);
	if (skinned) {
		vec2 h=hide(ring_s,ring_a);
		float slope=(hide(ring_s+.03,ring_a).x-hide(ring_s-.03,ring_a).x)/.06;
		crease=h.y;
		// along_v points toward the tail, the way ring_s grows.
		wn=normalize(wn-normalize(along_v)*slope*4.2);
		NORMAL=normalize((VIEW_MATRIX*vec4(wn,0.)).xyz);
	}
	vec2 uv=vec2(atan(local.y,local.x)*2.2,local.z*1.4);
	vec4 folds=texture(grain,uv*vec2(.21,.42));
	vec4 pores=texture(grain,uv*vec2(1.6,.55));
	vec4 crust=texture(grain,uv*vec2(.09,.13)+.31);
	vec3 base=mix(vec3(.098,.076,.059),vec3(.31,.24,.175),folds.b*.62+pores.g*.38);
	// Bristles and the throat of the rigid head keep their own paint.
	if (!skinned && (COLOR.g>.55 || COLOR.r<.2)) { base=pow(COLOR.rgb,vec3(2.2))*(.7+.4*pores.b); }
	base*=1.;
	// Sand rides in the creases and on whatever faces the sky.
	float settled=smoothstep(.15,.85,wn.y+.55*(crust.b-.5))*(COLOR.g>.55 && !skinned ? .1 : .66);
	base=mix(base,vec3(.55,.40,.25)*(.8+.35*pores.b),settled);
	base*=mix(.3,1.,crease);
	ALBEDO=base;
	NORMAL=normalize(NORMAL+vec3(folds.gb-.5,pores.b-.5)*.42);
	ROUGHNESS=.93-.12*pores.r;
	SPECULAR=.26;
	AO=mix(.35,1.,crease);
	AO_LIGHT_AFFECT=.4;
}
