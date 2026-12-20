shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never;
void fragment(){
	ALBEDO = COLOR.rgb*5.2;
	ALPHA = COLOR.a*smoothstep(0.,.47,UV.y)*(1.-smoothstep(.54,1.,UV.y));
}
