shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_back;
uniform vec3 impact = vec3(0.0,0.0,-1.0);
uniform float activation = 0.;
uniform float pulse = .0;
uniform float energy = 1.;
uniform float time = 0.;
varying vec3 p;
void vertex(){
	p=VERTEX;
}
void fragment(){
	float rim=pow(1.-abs(dot(NORMAL,VIEW)),3.2);
	float scan=smoothstep(.82,1.,sin(p.z*16.+time*5.3));
	float wave=pow(.5+.5*sin(p.z*3.7+time*3.4),3.);
	vec3 ink=mix(vec3(1.,.23,.07),vec3(.064,.81,1.),smoothstep(.05,.32,energy));
	float ring=exp(-pow(abs(length(p-impact)-(1.-pulse)*1.84)*9.,2.))*pulse;
	ALBEDO=ink*(.53+rim*1.8+wave*.19+pulse*.57+ring*4.0);
	ALPHA=clamp(activation*(.018+.24*rim+.046*wave+.021*scan)+ring*.89,.0,.72);
}
