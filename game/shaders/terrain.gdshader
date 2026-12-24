shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D survey : filter_linear, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grid_size = 128.0;
uniform vec3 sun_dir = vec3(0.4,0.6,-0.4);
uniform vec4 burrow = vec4(0.);
uniform vec2 worm_dir = vec2(0.,-1.);
uniform float weather = 0.0;
uniform float cloud_shade = .0;
// Signed world-space travel preserves phase when the wind changes direction.
uniform vec2 sand_offset = vec2(0.);
uniform float sand_strength = 0.;
// Rotor wash on the sand: x, z, strength and metres travelled.
uniform vec4 wash = vec4(0.);
uniform int stamp_count=0;
uniform vec4 stamp_pose[16];
uniform vec4 stamp_flow[16];
uniform vec4 stamp_rect;
const vec2 DOWNWIND = vec2(.96,-.28);
varying vec3 wp;
varying vec3 wn;
varying vec3 terrain_data;
varying float dist;
varying float wake;

vec4 topo(vec2 xz) {
	return textureLod(survey, xz*(1.0/24576.0)+vec2(.5001220703125),0.0);
}
float elevation(vec4 s) {return dot(s.rg,vec2(2040.,7.96875));}
float surf(vec2 xz) {return elevation(topo(xz));}

float worm_height(vec2 xz){
	vec2 d = xz - burrow.xz;
	float along = dot(d,worm_dir);
	float across = abs(dot(d,worm_dir.yx*vec2(1.,-1.)));
	float wave = exp(-pow(abs(across - 31. - along*.05)*.06,2.0));
	return (wave*8.5 + 15.*exp(-across*across*.0011))*smoothstep(-190.,-25.,along)*(1.-smoothstep(0.,35.,along))*burrow.w;
}

void vertex(){
	vec2 ij = VERTEX.xz;
	float mesh_step = MODEL_MATRIX[0][0];
	float edge = max(abs(ij.x),abs(ij.y));
	float morph = smoothstep(grid_size*.77,grid_size,edge);
	vec2 raw = MODEL_MATRIX[3].xz/mesh_step + ij;
	// Lock samples to world space. Both sides share the same snapped seam.
	vec2 p = mix(floor(raw),floor(raw*.5)*2.,morph)*mesh_step;
	VERTEX.xz = (p-MODEL_MATRIX[3].xz)/mesh_step;
	vec4 survey_value = topo(p);
	float h = elevation(survey_value);
	float radius = max(3.0,mesh_step*.57*(1.+morph));
	float dx = surf(p-vec2(radius,0.))-surf(p+vec2(radius,0.));
	float dz = surf(p-vec2(0.,radius))-surf(p+vec2(0.,radius));
	wake = 0.;
	if (burrow.w>.001 && distance(burrow.xz,p)<290.) {
		wake = worm_height(p);
		h += wake;
		dx += worm_height(p-vec2(radius,0.))-worm_height(p+vec2(radius,0.));
		dz += worm_height(p-vec2(0.,radius))-worm_height(p+vec2(0.,radius));
	}
	VERTEX.y = h;
	wn = normalize(vec3(dx,2.*radius,dz));
	NORMAL = normalize(vec3(dx*mesh_step,2.*radius,dz*mesh_step));
	wp = vec3(p.x,h,p.y);
	dist = length(CAMERA_POSITION_WORLD-wp);
	float shade = 0.;
	for(int i=0; i<6; i++){
		float r = 23.*exp2(float(i)*1.12);
		float wall = (surf(p + sun_dir.xz*r)-h)/r;
		shade = max(shade, smoothstep(sun_dir.y-.07,sun_dir.y+.04,wall));
	}
	terrain_data = vec3(survey_value.b,survey_value.a,shade);
}

// The swept rectangle is the intersection of three pairs of half planes.
// This also works for a sideways skid without rotating the shoe to face it.
float skid(vec2 point, vec2 extent, vec2 stroke, vec2 axis) {
	vec2 sides=abs(point)-extent-abs(stroke);
	return max(max(sides.x,sides.y),abs(dot(point,axis))-dot(extent,abs(axis)));
}

vec3 compression(vec2 uv, float irregularity) {
	float deep=0.;
	float berm=0.;
	float ridges=0.;
	for (int i=0;i<stamp_count;i++) {
		vec4 pose=stamp_pose[i];
		vec2 r=uv-pose.xy;
		if (dot(r,r)>81.) continue;
		vec4 flow=stamp_flow[i];
		vec2 side=pose.zw;
		vec2 q=vec2(dot(r,side),dot(r,vec2(-side.y,side.x)));
		vec2 axis=dot(flow.xy,flow.xy)>.00001 ? normalize(vec2(-flow.y,flow.x)) : vec2(1.,0.);
		float d=100.;
		float flute=0.;
		if (flow.w>.5) {
			d=skid(q+vec2(0.,.68),vec2(.82,2.47),flow.xy,axis);
			flute=cos(q.x*17.);
		} else {
			for(int k=0;k<4;k++){
				vec2 v=q-vec2(k<2?-1.7:1.7,k%2==0?-2.9:2.03);
				d=min(d,skid(v,vec2(.187,.84),flow.xy,axis));
			}
			flute=cos((abs(q.x)-1.7)*56.);
		}
		d+=irregularity*.105;
		float dip=(1.-smoothstep(-.08,.045,d))*flow.z;
		if(dip>deep){ deep=dip; ridges=flute; }
		berm=max(berm,(1.-smoothstep(.012,.162,abs(d-.094)))*flow.z);
	}
	return vec3(deep,berm,ridges);
}

void fragment(){
	vec3 nw = normalize(wn);
	vec2 dir = normalize(vec2(.46,.88));
	vec2 uv = wp.xz;
	vec4 small_tex = texture(grain, uv / 25. + vec2(.001*sin(uv.x*.1),.003*sin(uv.y*.2)));
	vec4 medium_tex = texture(grain, uv/155.+small_tex.b*.008);
	vec4 large_tex = texture(grain, vec2(uv.x+uv.y*.46,uv.y-uv.x*.41)/1480.);
	float closeup = 1.-smoothstep(24.,138.,dist);
	float mid = 1.-smoothstep(380.,1950.,dist);
	float ripple = (small_tex.r-.45)*closeup*.43 + (medium_tex.r-.45)*.091*mid;
	float slope = 1.-nw.y;
	float stone = smoothstep(.28,.82,terrain_data.x+1.5*slope+.42*(medium_tex.b-.45)+.33*(large_tex.b-.48));
	float dust = large_tex.b*.8+medium_tex.b*.38+small_tex.b*.12;
	float stripe = (medium_tex.g-.5)*.066 + (large_tex.g-.5)*.12;
	float dune_light = clamp(.13 + dust*.47 + .16*nw.y + stripe + (small_tex.a-.5)*.09*closeup,.0,1.);
	vec3 sand = mix(vec3(.229,.087,.025),vec3(.87,.51,.226), dune_light);
	sand *= 1.+.09*stripe+.085*(small_tex.g-.5)*closeup;
	sand *= 1.+(small_tex.a-.5)*.17*closeup;
	vec2 cliff_uv = vec2(uv.x-uv.y*.69,wp.y*1.6+medium_tex.b*4.+large_tex.g*3.);
	vec4 cliff = texture(grain,cliff_uv/88.);
	float bands = .5+.5*sin(wp.y*.35+large_tex.b*4.+medium_tex.b*.8);
	float fault = clamp(.17 +.63*large_tex.b+.16*bands+.23*cliff.g-.23*cliff.b+.18*(small_tex.b-.45),0.,1.);
	vec3 rock = mix(vec3(.045,.024,.018),vec3(.36,.185,.088),fault);
	rock *= .59+.56*cliff.g+.21*(cliff.a-.5)*closeup+.265*medium_tex.g;
	// Strata: warped layers of differing hardness and colour. Only steep faces show them.
	float steep = smoothstep(.2,.55,slope);
	float layer_y = wp.y*.115 + (large_tex.b-.5)*1.7 + (medium_tex.b-.5)*.5;
	float layer_id = floor(layer_y);
	float layer_t = fract(layer_y);
	float layer_rand = fract(sin(layer_id*12.9898+3.7)*43758.5453);
	// Hard layers stand proud with a lit lip and a dark undercut below.
	float hard = step(.5,layer_rand);
	float lip = smoothstep(.0,.18,layer_t)*(1.-smoothstep(.18,.34,layer_t));
	float under = 1.-smoothstep(.0,.2,layer_t);
	vec3 tone_a = vec3(1.08,.92,.78);
	vec3 tone_b = vec3(.78,.74,.82);
	vec3 tone_c = vec3(1.0,.7,.55);
	vec3 layer_tone = mix(mix(tone_a,tone_b,smoothstep(.25,.55,layer_rand)),tone_c,smoothstep(.7,.95,layer_rand));
	rock *= mix(vec3(1.),layer_tone*(.86+.3*hard),steep);
	rock *= 1.+steep*(.17*lip*hard-.26*under*(1.-hard));
	// Rain streaks run down the face, drawn along gravity and fading with distance.
	float streak_tex = texture(grain,vec2(uv.x*.9+uv.y*.7,wp.y*.012)/9.).g;
	rock *= 1.-steep*.2*smoothstep(.45,.8,streak_tex)*mid;
	float lee = clamp(.56 - dot(nw,sun_dir)*.92,0.,1.);
	vec3 surface = mix(sand,rock,stone);
	surface = mix(vec3(dot(surface,vec3(.34,.52,.14))),surface,.66)*vec3(1.03,1.,.955);
	surface *= vec3(1.-.16*lee,1.-.154*lee,1.-.039*lee);
	surface *= (1.-terrain_data.z*.405) * clamp(terrain_data.y,.36,1.);
	vec2 sand_n = dir*ripple + (small_tex.gb-.5)*.048*closeup;
	// Wind ripples: hand-sized crests near the camera, broad ridges further out.
	// Each band fades before its wavelength drops under a few pixels.
	if (dist<620. && stone<.99) {
		float warp = medium_tex.b*9.+large_tex.b*17.;
		float along_wind = dot(uv,dir);
		float flat_sand = (1.-stone)*(1.-smoothstep(.12,.4,slope));
		float fine_w = (1.-smoothstep(14.,85.,dist))*flat_sand;
		float broad_w = (1.-smoothstep(150.,620.,dist))*flat_sand*(.35+.65*smoothstep(.35,.65,large_tex.g));
		float fine_p = along_wind*5.2+warp*2.3+small_tex.b*2.4;
		float broad_p = along_wind*.66+warp*.9+medium_tex.g*1.7;
		sand_n += dir*(cos(fine_p)*.115*fine_w+cos(broad_p)*.105*broad_w);
		surface *= 1.+.05*sin(fine_p)*fine_w+.055*sin(broad_p)*broad_w;
	}
	if (stone<.95 && slope<.42 && dist<1100.) {
		// Low snaking streamers, in gusts, thinning out on slopes and rock.
		float gust = smoothstep(.4,.62,textureLod(grain,(uv-sand_offset*.55)/760.,2.).b);
		float strength = mix(gust,1.,sand_strength*.6)*sand_strength*(1.-smoothstep(500.,1100.,dist))*(1.-smoothstep(.16,.42,slope));
		float sheet = 0.;
		if (strength>.02) {
			vec2 moved = uv-sand_offset;
			float run = dot(moved,DOWNWIND);
			float across = dot(moved,vec2(-DOWNWIND.y,DOWNWIND.x))+textureLod(grain,uv/1480.,5.).b*70.;
			float thread = texture(grain,vec2(run/150.,across/17.)).g*.6+texture(grain,vec2(dot(uv-sand_offset*1.3,DOWNWIND)/64.,across/6.5)).b*.4;
			sheet = smoothstep(.44,.76,thread)*strength;
		}
		vec2 away = uv-wash.xy;
		float r = length(away);
		if (wash.z>.01 && r<60.) {
			float turn = atan(away.y,away.x)/TAU;
			float ray = textureLod(grain,vec2((r-wash.w)/46.,turn*3.),1.).g*.6+textureLod(grain,vec2((r-wash.w*1.3)/21.,turn*7.),1.).b*.4;
			sheet = max(sheet,smoothstep(.42,.72,ray)*wash.z*smoothstep(5.,16.,r)*(1.-smoothstep(18.,60.,r)));
		}
		surface = mix(surface,vec3(.80,.61,.42),sheet*.55*(1.-stone));
	}
	if (stamp_count>0 && dist<118. && stone<.94 && all(greaterThan(uv,stamp_rect.xy)) && all(lessThan(uv,stamp_rect.zw))) {
		vec3 print_data=compression(uv,small_tex.g-.5);
		float depth=print_data.x*(1.-stone);
		float rim=print_data.y*(1.-stone);
		float fade=1.-smoothstep(52.,118.,dist);
		surface *= 1.+fade*(rim*.30-depth*(.51+print_data.z*.071));
		sand_n *= 1.-depth*.85;
	}
	vec2 rock_n = (cliff.gb-.5)*.42 + (medium_tex.gb-.5)*.39;
	// Ledge relief: tilt the face normal up on lips and down under overhangs.
	rock_n += nw.xz*steep*(.5*lip*hard-.45*under*(1.-hard))*closeup*2.;
	vec2 bumps = mix(sand_n,rock_n,stone);
	nw = normalize(nw+vec3(bumps.x,.0,bumps.y)*mid);
	if (wake>.01) {surface *= 1.+wake*.016;}
	// Slow cloud shadows, broken up like the deck overhead.
	float deck = textureLod(grain,uv/9200.+vec2(TIME*.0011,TIME*.0004),0.).b*.7+large_tex.b*.3;
	surface *= 1.-cloud_shade*smoothstep(.49,.63,deck);
	ALBEDO = surface;
	NORMAL = normalize((VIEW_MATRIX*vec4(nw,.0)).xyz);
	SPECULAR = mix(.18,.245,stone);
	ROUGHNESS = mix(.84,.89,stone)-.09*small_tex.r*closeup;
	AO = mix(.4,1.,terrain_data.y);
	AO_LIGHT_AFFECT = .33;
}
