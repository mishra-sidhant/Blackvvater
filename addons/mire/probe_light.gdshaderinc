uniform samplerCube mire_sky : filter_linear_mipmap;
uniform mat3 mire_sky_orientation;
uniform vec2 mire_sky_energy = vec2(1.0);
varying vec3 sky_diffuse;

vec3 mire_irradiance(vec3 world_normal) {
	return textureLod(mire_sky,mire_sky_orientation*world_normal,5.0).rgb*mire_sky_energy.x;
}

vec3 mire_indirect(vec3 world_reflection,float nv,vec3 albedo,float rough,float spec,float ao,vec4 mirror) {
	vec3 sky=textureLod(mire_sky,mire_sky_orientation*world_reflection,rough*5.0).rgb*mire_sky_energy.y;
	vec4 r=rough*vec4(-1.0,-0.0275,-0.572,0.022)+vec4(1.0,0.0425,1.04,-0.04);
	float a004=min(r.x*r.x,exp2(-9.28*nv))*r.x+r.y;
	vec2 dfg=vec2(-1.04,1.04)*a004+r.zw;
	float f0=0.16*spec*spec;
	return sky_diffuse*albedo*ao+mix(sky,mirror.rgb,mirror.a)*max(0.0,f0*dfg.x+dfg.y);
}
