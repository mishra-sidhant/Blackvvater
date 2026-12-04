shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D veins : source_color, filter_linear_mipmap, repeat_disable;
void fragment() {
	vec3 detail=texture(veins,UV).rgb;
	ALBEDO=COLOR.rgb*detail*0.70;
	ROUGHNESS=mix(0.34,0.71,detail.g);
	SPECULAR=0.32;
}
