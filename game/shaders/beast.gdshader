shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grain : filter_linear_mipmap,repeat_enable;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
	vec2 uv = (local.xy+local.z*vec2(.41,.53))*vec2(3.27,1.22);
	vec4 bands=texture(grain,uv*.312);
	vec4 scales=texture(grain,uv*2.3);
	float strata = smoothstep(.42,.86,bands.g*.56+scales.g*.31+bands.b*.23);
	ALBEDO=pow(COLOR.rgb,vec3(2.2))*(.67+.29*bands.b+.44*scales.b+.23*strata);
	NORMAL=normalize(NORMAL+vec3(bands.gb-.5,scales.b-.5)*.37);
	ROUGHNESS=.89-.26*strata;
	SPECULAR=.32;
	if(UV.x<0.){EMISSION=ALBEDO*abs(UV.x);}
}
