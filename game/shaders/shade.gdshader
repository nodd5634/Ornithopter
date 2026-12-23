shader_type spatial;
render_mode unshaded, cull_disabled;
// Casts the shadow of a blurred blade: shape only, none of the paint work.
instance uniform float flex = 0.;
instance uniform float reach = 99.;

void vertex(){
	VERTEX.y += VERTEX.x*VERTEX.x*flex;
	VERTEX.x = clamp(VERTEX.x,-reach,reach);
}
