shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

const bool economy_surface = false;
#include "fields.gdshaderinc"
#include "shading.gdshaderinc"
