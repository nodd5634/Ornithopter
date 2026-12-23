shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
// What one exposure of the eye collects from a beating blade. Every point of the
// stroke is crossed twice a beat; only crossings inside the last exposure leave
// a trace, fresh ones stronger, slow ones near the turns denser.
// UV.x span 0..1, UV.y stroke 0..1, UV2.x chord -1..1, UV2.y 0 fan / 1 end cap.
instance uniform vec2 arc = vec2(0.);
instance uniform float mirror = 1.;
instance uniform float opacity = 0.;
instance uniform float bend = 0.;
instance uniform float pitch = 0.;
instance uniform float span_length = 12.8;
instance uniform float cut = 1.;
// Crank angle now, and how much of a turn one exposure spans, both in radians.
instance uniform vec2 window = vec2(0.,3.);
uniform float solar_power = 1.;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying float t;
varying float u;
varying float chord;
varying float cap;
varying float board;

void vertex(){
	t = UV.x;
	u = UV.y;
	chord = UV2.x;
	cap = UV2.y;
	board = VERTEX.x;
	float width = mix(.12,.5,smoothstep(.03,.24,t))*(1.-.62*smoothstep(.55,1.,t));
	vec3 p = vec3(VERTEX.x*span_length*t,.087*t*t,.72*t*t*t-.17*t+chord*width);
	p.y += p.x*p.x*bend*(1.-2.*u)-chord*width*pitch*cos(u*3.14159);
	// arc is already signed for side and layer; the sheet turns about the hinge axis.
	float a = mix(arc.x,arc.y,u);
	float c = cos(a);
	float s = sin(a);
	VERTEX = vec3(p.x*c-p.y*s,p.x*s+p.y*c,p.z);
	NORMAL = vec3(-s,c,0.)*mirror;
}

float trace(float crossing){
	float age = mod(window.x-crossing,TAU);
	return smoothstep(0.,.4,age)*(1.-smoothstep(window.y*.3,window.y,age));
}

void fragment(){
	if (t>cut) { discard; }
	float x = clamp(u*2.-1.,-.999,.999);
	float at = asin(x);
	float slow = 1./sqrt(max(.09,1.-x*x));
	float crossed = (trace(at)+trace(PI-at))/window.y;
	// A little of the whole beat stays, as the eye's own persistence.
	float seen = mix(crossed,.23,.22)*slow;
	float turned = trace(u<.5 ? -PI*.5 : PI*.5);
	float streak = .72+.56*texture(grain,vec2(t*1.7+chord*.13,.37)).g;
	// Inboard the blade is wide against the short path it covers; the tip is all path.
	float along = smoothstep(.08,.3,t)*mix(1.,.42,smoothstep(.2,1.,t))*(1.-smoothstep(.6,1.,t));
	float facing = abs(dot(normalize(NORMAL),VIEW));
	float sheet = .72*seen;
	float edge = 1.-smoothstep(.2,1.,abs(chord));
	float a = mix(sheet,.62*edge*turned*facing,cap)*streak*along;
	ALBEDO = mix(vec3(.13,.108,.08),vec3(.27,.225,.16),streak*.6);
	ROUGHNESS = .8;
	// The tip lamp draws its own arc.
	float lamp = (1.-smoothstep(.0,.016,abs(t-.953)))*step(.4,chord)*(1.-cap);
	EMISSION = (board<0. ? vec3(1.,.07,.02) : vec3(.3,1.,.68))*lamp*1.6;
	ALPHA = clamp(opacity*(a+lamp*crossed*slow*mix(.24,.025,solar_power)),0.,.7);
}
