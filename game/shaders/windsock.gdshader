shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
instance uniform float tension=0.7;
instance uniform float phase=0.;
void vertex(){
	float z=VERTEX.z;
	float t=clamp(z/6.24,0.,1.);
	float curl=sin(TIME*5.+phase-t*5.)*.12*t;
	float droop=1.33*(1.-tension)*(.56+.44*t)+curl;
	float wave=t*t*(.26+.18*tension)*sin(TIME*7.+phase-t*8.);
	mat2 pitch=mat2(vec2(cos(droop),sin(droop)),vec2(-sin(droop),cos(droop)));
	if(z>-.1){
		VERTEX.yz=pitch*VERTEX.yz;
		NORMAL.yz=pitch*NORMAL.yz;
		VERTEX.x+=wave;
	}
	VERTEX.z+=1.65;
}
void fragment(){
	vec3 albedo=pow(COLOR.rgb,vec3(2.2));
	ALBEDO=albedo;
	EMISSION=albedo*.11;
	ROUGHNESS=.95;
	if(!FRONT_FACING) NORMAL=-NORMAL;
}
