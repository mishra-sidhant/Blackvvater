uniform sampler2D basin : filter_linear, repeat_disable;
uniform sampler2D ground_state : filter_linear, repeat_disable;
uniform sampler2D water_state : filter_linear, repeat_disable;
#ifdef MIRE_FAST_SURFACE
uniform sampler2D silt_color : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D silt_surface : filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_color : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D litter_surface : filter_linear_mipmap, repeat_enable;
#else
uniform sampler2D silt_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D silt_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_surface : filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform sampler2D breeze : filter_linear_mipmap, repeat_enable;
#ifdef MIRE_FAST_SURFACE
uniform sampler2D fronds : source_color, filter_linear_mipmap, repeat_enable;
#else
uniform sampler2D fronds : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
uniform vec2 elevation = vec2(-0.5,1.1);
uniform float basin_span = 48.0;
uniform float level = 0.0;
uniform float duckweed_cover : hint_range(0.0,1.0) = 0.62;
uniform float wind : hint_range(0.0,2.0) = 0.58;
uniform bool dynamic_fields = false;
uniform bool isolated_pools = false;
uniform bool soil_only = false;
uniform bool has_bank_reflection = false;
uniform sampler2D bank_reflection : filter_linear, repeat_disable;
uniform mat4 mirror_projection;
uniform vec4 micro_rings[6];
uniform bool rings_active=false;
uniform float ring_clock=0.0;
const float PATCH = 10.24;
varying vec2 loc;

float bed_height(vec2 rg) { return mix(elevation.x,elevation.y,dot(rg,vec2(256.0,1.0))/257.0); }

// Below-datum soil can still be exposed when a finite pond is isolated by a bank.
float soil_wetness(float capillary, float depth, float compaction) {
	if (!isolated_pools) return capillary;
	return capillary*mix(0.27,1.0,max(smoothstep(0.0005,0.012,depth),compaction*0.78));
}

vec3 sample_water(vec2 pos, vec2 uv, float bed) {
	vec3 still = vec3(level,max(level-bed,0.0),0.0);
	if (!dynamic_fields) { return still; }
	float inner = 1.0-smoothstep(PATCH*0.5-0.16,PATCH*0.5,max(abs(pos.x),abs(pos.y)));
	vec4 field=textureLod(water_state,uv,0.0);
	return mix(still,vec3(level+field.r/max(field.a,0.001),field.gb),inner);
}

#ifndef MIRE_FAST_SURFACE
void vertex() {
	loc = VERTEX.xz;
	vec2 uv = loc/PATCH+0.5;
	float bed = bed_height(textureLod(basin,loc/basin_span+0.5,0.0).rg);
	if (dynamic_fields || soil_only) { bed += textureLod(ground_state,uv,0.0).r; }
	vec3 lake = sample_water(loc,uv,bed);
	VERTEX.y = mix(bed,max(bed,lake.r),smoothstep(0.0001,0.0025,lake.g));
}
#endif
