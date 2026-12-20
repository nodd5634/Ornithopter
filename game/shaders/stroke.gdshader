shader_type spatial;
render_mode unshaded,cull_back,depth_draw_never,shadows_disabled;
instance uniform float opacity = .0;
instance uniform float flex = .0;
varying float reach;
void vertex(){
	reach = smoothstep(1.,7.,abs(VERTEX.x));
	VERTEX.y += VERTEX.x*VERTEX.x*flex;
}
void fragment(){
	ALBEDO = pow(COLOR.rgb,vec3(2.2))*.62+vec3(.052,.042,.03);
	ALPHA = opacity*reach;
}
