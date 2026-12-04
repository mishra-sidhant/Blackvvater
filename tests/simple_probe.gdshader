shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, ambient_light_disabled;
#define MIRE_FAST_SURFACE
#include "../addons/mire/fields.gdshaderinc"
#include "../addons/mire/probe_light.gdshaderinc"

void vertex() {
	loc=VERTEX.xz;
	float bed=bed_height(textureLod(basin,loc/basin_span+0.5,0.0).rg);
	VERTEX.y=max(bed,level);
	sky_diffuse=mire_irradiance(normalize(MODEL_NORMAL_MATRIX*NORMAL));
}

void fragment() {
	float bed=bed_height(textureLod(basin,loc/basin_span+0.5,0.0).rg);
	float depth=max(0.0,level-bed);
	float water=smoothstep(0.001,0.009,depth)*smoothstep(0.0,0.003,depth);
	vec3 color=mix(texture(silt_color,loc/1.82).rgb,vec3(0.025,0.032,0.017),water);
	float rough=mix(0.67,0.10,water);
	vec3 n=normalize(NORMAL);
	ALBEDO=color;
	ROUGHNESS=rough;
	EMISSION=mire_indirect(mat3(INV_VIEW_MATRIX)*reflect(-VIEW,n),max(0.0,dot(n,VIEW)),color,rough,0.5,1.0,vec4(0.0));
}
