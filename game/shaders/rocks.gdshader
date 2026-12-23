shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 p;
varying float height;
varying vec3 dye;
varying vec3 region;
void vertex(){
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	height=VERTEX.y;
	dye=COLOR.rgb;
	region=INSTANCE_CUSTOM.a>0. ? INSTANCE_CUSTOM.rgb : vec3(1.);
}
void fragment(){
	vec2 face = vec2(p.x*.61-p.z,p.y*1.39);
	vec4 n = texture(grain,face*.072);
	vec4 fine = texture(grain,(face+vec2(n.b)*.11)*.416);
	float band=.55+.45*sin(p.y*2.17+n.b*4.4);
	vec3 mineral = mix(vec3(.071,.031,.017),vec3(.36,.178,.078),.27*band+n.b*.45+n.g*.21);
	vec3 color = mix(mineral,vec3(.402,.201,.079),.66*(1.-smoothstep(-.15,.72,height)));
	color *= region;
	color *= dye.g*1.33*(.71+.34*fine.b+.26*fine.g);
	color = mix(vec3(dot(color,vec3(.34,.52,.14))),color,.66)*vec3(1.03,1.,.955);
	NORMAL = normalize(NORMAL+vec3(fine.gb-.5,n.b-.5)*.265);
	ALBEDO = color;
	ROUGHNESS = .93;
	SPECULAR = .18;
}
