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

void sky(){
	vec3 d = EYEDIR;
	float up = max(.0,d.y);
	float alignment = max(.0,dot(solar,d));
	float horizon_band = exp(-pow(up+.001,.79)*4.3);
	vec3 color = mix(zenith,horizon,horizon_band);
	color += sunlight*(.045*pow(alignment,3.)+.33*pow(alignment,15.)+.42*pow(alignment,93.)+1.2*pow(alignment,810.))*daylight;
	vec2 uv = (d.xz/(up+.06))*.062;
	uv.x += clock_offset;
	float cirrus = texture(noise_map,uv*vec2(.63,1.05)).b*.77 + texture(noise_map,uv*vec2(.86,2.8)+vec2(.2,.6)).g*.23;
	float wisps = smoothstep(.48,.78,cirrus)*smoothstep(.01,.18,up)*.29;
	color = mix(color,sunlight*(.12+.8*daylight),wisps);
	float cos_dist = length(d-solar);
	float disc = 1.-smoothstep(scale_sun*.917,scale_sun,cos_dist);
	color += vec3(1.,.94,.8)*disc*12.*daylight;
	vec3 moon = normalize(vec3(.55,.29,-.89));
	float mask = 1.-smoothstep(.0505,.0519,length(moon-d));
	vec3 sphere = normalize((d-moon)*19.4-moon*sqrt(max(.0,1.-pow(length(d-moon)*19.4,2.))));
	float moon_lit = smoothstep(-.12,.88,dot(sphere,solar));
	color += vec3(.31,.30,.26)*mask*moon_lit*(.31+.33*texture(noise_map,d.xy*10.).b);
	vec3 sandstorm = horizon*(.72+.17*cirrus);
	COLOR = mix(color,sandstorm,storm*.985);
}
