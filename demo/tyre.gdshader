shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D clay : filter_linear_mipmap, repeat_enable;
varying vec3 wheel_position;
varying float sidewall;

void vertex() {
	wheel_position=VERTEX;
	sidewall=abs(NORMAL.x);
}

void fragment() {
	// Local coordinates keep the dirt locked to the sidewall as the tyre rotates.
	float radius=length(wheel_position.yz);
	vec2 scan_uv=wheel_position.yz*1.91+vec2(wheel_position.x*1.3,0.1);
	vec4 soil=texture(clay,scan_uv);
	float rubbed=smoothstep(0.29,0.52,soil.b+0.08*sin(radius*93.0));
	float shoulder=smoothstep(0.20,0.40,radius);
	vec3 rubber=mix(vec3(0.027,0.025,0.020),vec3(0.076,0.069,0.054),rubbed);
	vec3 dirt=vec3(0.137,0.101,0.066)*(0.44+soil.b);
	ALBEDO=mix(rubber,dirt,rubbed*(0.16+0.57*shoulder));
	ROUGHNESS=clamp(0.57+0.25*soil.a+0.08*sidewall,0.48,0.88);
	SPECULAR=0.36;
}
