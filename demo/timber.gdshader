shader_type spatial;
uniform sampler2D bark_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_arm : filter_linear_mipmap, repeat_enable;
uniform float level=0.0;
varying float altitude;
varying flat float reflected_view;
void vertex(){
	altitude=(MODEL_MATRIX*vec4(VERTEX,1.0)).y;
	reflected_view=CAMERA_VISIBLE_LAYERS==2u ? 1.0:0.0;
}
void fragment(){
	if(reflected_view>0.5 && altitude<level-0.001) discard;
	vec3 scan=texture(bark_color,UV).rgb;
	vec3 arm=texture(bark_arm,UV).rgb;
	float wet=1.0-smoothstep(-0.015,0.11,altitude-level+(arm.r-0.65)*0.037);
	ALBEDO=scan*mix(vec3(0.88,0.91,0.83),vec3(0.35,0.40,0.34),wet);
	NORMAL_MAP=texture(bark_normal,UV).rgb;
	ROUGHNESS=mix(clamp(arm.g,0.48,0.95),0.23+0.16*arm.g,wet);
	AO=arm.r;
}
