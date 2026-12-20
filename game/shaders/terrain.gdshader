shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D survey : filter_linear, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grid_size = 128.0;
uniform vec3 sun_dir = vec3(0.4,0.6,-0.4);
uniform vec4 burrow = vec4(0.);
uniform vec2 worm_dir = vec2(0.,-1.);
uniform float weather = 0.0;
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
	float wave = exp(-pow(abs(across - 19. - along*.05)*.09,2.0));
	return (wave*6.0 + 11.*exp(-across*across*.0021))*smoothstep(-190.,-25.,along)*(1.-smoothstep(0.,35.,along))*burrow.w;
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
	if (burrow.w>.001 && distance(burrow.xz,p)<230.) {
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
	float lee = clamp(.56 - dot(nw,sun_dir)*.92,0.,1.);
	vec3 surface = mix(sand,rock,stone);
	surface *= vec3(1.-.16*lee,1.-.154*lee,1.-.039*lee);
	surface *= (1.-terrain_data.z*.405) * clamp(terrain_data.y,.36,1.);
	vec2 sand_n = dir*ripple + (small_tex.gb-.5)*.048*closeup;
	vec2 rock_n = (cliff.gb-.5)*.42 + (medium_tex.gb-.5)*.39;
	vec2 bumps = mix(sand_n,rock_n,stone);
	nw = normalize(nw+vec3(bumps.x,.0,bumps.y)*mid);
	if (wake>.01) {surface *= 1.+wake*.016;}
	ALBEDO = surface;
	NORMAL = normalize((VIEW_MATRIX*vec4(nw,.0)).xyz);
	SPECULAR = mix(.18,.245,stone);
	ROUGHNESS = mix(.84,.89,stone)-.09*small_tex.r*closeup;
	AO = mix(.4,1.,terrain_data.y);
	AO_LIGHT_AFFECT = .33;
}
