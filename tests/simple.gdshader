shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "../addons/mire/fields.gdshaderinc"

void fragment() {
	vec2 uv=loc/PATCH+0.5;
	float bed=bed_height(textureLod(basin,loc/basin_span+0.5,0.0).rg);
	if (dynamic_fields) { bed+=textureLod(ground_state,uv,0.0).r; }
	vec3 lake=sample_water(loc,uv,bed);
	float water=smoothstep(0.001,0.009,lake.x-bed)*smoothstep(0.0,0.003,lake.y);
	ALBEDO=mix(texture(silt_color,loc/1.82).rgb,vec3(0.025,0.032,0.017),water);
	ROUGHNESS=mix(0.67,0.10,water);
}
