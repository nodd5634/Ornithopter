shader_type sky;
render_mode use_debanding;
uniform vec3 solar = vec3(-.5,.4,-.8);
uniform vec3 zenith : source_color = vec3(.21,.36,.46);
uniform vec3 horizon : source_color = vec3(.96,.78,.55);
uniform vec3 sunlight : source_color = vec3(1.,.85,.61);
uniform sampler2D noise_map : filter_linear_mipmap,repeat_enable;
uniform float storm : hint_range(0,1) = 0.0;
uniform float clock_offset = 0.;
uniform float daylight = 1.;
uniform float scale_sun = .011;
uniform float afterglow = 0.;
uniform vec3 glow : source_color = vec3(1.,.48,.24);

float cloud_field(vec2 uv){
	vec2 warp = (textureLod(noise_map,uv*.31,0.).gb-.5)*.06;
	float n = textureLod(noise_map,uv*vec2(.43,.51)+warp,1.).b*.53;
	n += textureLod(noise_map,uv*1.07+warp+vec2(.37,.11),1.).b*.27;
	n += textureLod(noise_map,uv*2.63+warp+vec2(.13,.71),1.).b*.13;
	return n+textureLod(noise_map,uv*6.1+vec2(.53,.29),1.).b*.07;
}

vec3 star_layer(vec3 d, float cells, float rarity){
	// Cube-face cells keep star size even across the dome, with no pole pinch.
	vec3 a = abs(d);
	float m = max(a.x,max(a.y,a.z));
	vec2 face = m==a.y ? d.xz/a.y : (m==a.x ? d.zy/a.x+vec2(7.) : d.xy/a.z+vec2(19.));
	vec2 grid = face*cells;
	vec2 id = floor(grid);
	vec3 h = fract(sin(vec3(dot(id,vec2(127.1,311.7)),dot(id,vec2(269.5,183.3)),dot(id,vec2(419.2,371.9))))*43758.5453);
	float r = length(fract(grid)-.5-(h.xy-.5)*.6);
	float lum = step(rarity,h.z)*(pow((h.z-rarity)/(1.-rarity),9.)*2.1+.075+.1*h.y);
	return mix(vec3(1.,.82,.66),vec3(.72,.84,1.),h.x)*lum*(1.-smoothstep(.0,.13,r));
}

void sky(){
	vec3 d = EYEDIR;
	float up = max(.0,d.y);
	float alignment = max(.0,dot(solar,d));
	float horizon_band = exp(-pow(up+.001,.85)*5.8);
	vec3 color = mix(zenith*1.21,horizon*1.37,horizon_band);
	color += vec3(.025,.068,.12)*daylight*(1.-exp(-up*3.6));
	color += sunlight*(.045*pow(alignment,3.)+.33*pow(alignment,15.)+.62*pow(alignment,60.)+1.7*pow(alignment,620.))*daylight;
	// Twilight: warm band hugging the horizon toward the (possibly set) sun, cool belt opposite.
	vec2 flat_d = normalize(d.xz+vec2(1e-4));
	vec2 flat_s = normalize(solar.xz+vec2(1e-4));
	float facing = dot(flat_d,flat_s)*.5+.5;
	float low = exp(-max(d.y,-.02)*7.5);
	color += glow*afterglow*low*(.18+1.05*pow(facing,3.));
	color = mix(color,color*vec3(.78,.74,.95),afterglow*low*(1.-facing)*.35);
	float night = 1.-smoothstep(.0,.42,daylight+afterglow*.5);
	vec3 moon = normalize(vec3(.55,.29,-.89));
	if (night>.01) {
		float river = exp(-pow(dot(d,normalize(vec3(.62,.38,.68)))*3.4,2.));
		float dust_lane = texture(noise_map,d.xz*.8+d.y*.6).b;
		vec3 stars = star_layer(d,58.,.88)+star_layer(d.yzx,126.,.84-.3*river)*.7;
		stars += vec3(.052,.056,.082)*river*smoothstep(.3,.75,dust_lane);
		color += stars*night*smoothstep(.0,.2,d.y);
	}
	// Broken cloud deck: thickness from warped octaves, relief from a second
	// sample toward the light, thin edges that let the light through.
	vec2 uv = d.xz/(up+.13)*.2;
	uv.x += clock_offset;
	vec3 key = daylight>.12 ? solar : moon;
	float field = up>.0 ? cloud_field(uv) : .5;
	// Clear sky needs no lighting sample.
	float toward = field>.5 && up>.01 ? cloud_field(uv+normalize(key.xz+vec2(1e-4))*.06) : field;
	float cover = smoothstep(.505,.67,field)*smoothstep(.015,.2,up);
	float relief = clamp(.56+(field-toward)*4.2,0.,1.);
	float thin = 1.-smoothstep(.0,.75,cover);
	float ahead = pow(max(0.,dot(key,d)),6.);
	vec3 day_lit = sunlight*(.98+.55*ahead*thin);
	vec3 day_shade = mix(zenith,horizon,.52)*.86;
	vec3 night_lit = vec3(.105,.125,.18)*(1.+1.5*ahead);
	vec3 night_shade = vec3(.021,.026,.046);
	vec3 cloud = mix(mix(night_shade,night_lit,relief),mix(day_shade,day_lit,relief),smoothstep(.0,.5,daylight));
	cloud += glow*afterglow*(.12+.75*pow(facing,2.))*(.35+.65*relief);
	color = mix(color,cloud,cover*mix(.52,.78,relief)*.92);
	float cirrus = field;
	float cos_dist = length(d-solar);
	float disc = 1.-smoothstep(scale_sun*.917,scale_sun,cos_dist);
	color += vec3(1.,.94,.8)*disc*12.*daylight;
	float mask = 1.-smoothstep(.0505,.0519,length(moon-d));
	vec3 sphere = normalize((d-moon)*19.4-moon*sqrt(max(.0,1.-pow(length(d-moon)*19.4,2.))));
	float moon_lit = smoothstep(-.12,.88,dot(sphere,solar));
	color += vec3(.31,.30,.26)*mask*moon_lit*(.31+.33*texture(noise_map,d.xy*10.).b);
	// Dust wall: bright near the ground toward the sun, brown and dim overhead.
	vec3 sandstorm = horizon*(.5+.42*cirrus)*mix(vec3(1.12,1.04,.94),vec3(.6,.5,.42),smoothstep(-.02,.55,d.y));
	sandstorm += sunlight*.34*pow(alignment,5.)*daylight;
	COLOR = mix(color,sandstorm,storm*.985);
}
