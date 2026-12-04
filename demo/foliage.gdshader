shader_type spatial;
render_mode cull_disabled, diffuse_burley;
varying vec4 blade;
void vertex(){
	blade=COLOR;
	vec3 base=MODEL_MATRIX[3].xyz;
	float sway=sin(dot(base.xz,vec2(0.69,0.4))+TIME*1.15)+0.32*sin(base.z*1.4+TIME*2.3);
	VERTEX.x+=sway*0.019*UV.y*UV.y;
	VERTEX.z+=sway*0.008*UV.y*UV.y;
}
void fragment(){
	float grain=0.93+0.07*cos(UV.x*37.0+2.0*sin(UV.y*12.0));
	float rib=1.0+0.13*(1.0-smoothstep(0.025,0.13,abs(UV.x-0.5)));
	ALBEDO=blade.rgb*grain*rib;
	ROUGHNESS=0.58+0.18*(1.0-blade.a);
	SPECULAR=0.22;
	BACKLIGHT=blade.rgb*0.47;
}
