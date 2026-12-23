shader_type spatial;
render_mode blend_mix,depth_draw_never,diffuse_burley,specular_schlick_ggx;
// A blade in full beat: the hull surface, seen through its own motion.
#define VEIL
#include "res://shaders/hull.gdshaderinc"
