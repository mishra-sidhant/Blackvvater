#define MIRE_FAST_SURFACE
#include "fields.gdshaderinc"
#ifdef MIRE_SKY_PROBE
#include "probe_light.gdshaderinc"
#endif

uniform sampler2D land_cache : filter_linear, repeat_disable;
uniform sampler2D pond_cache : filter_linear, repeat_disable;
uniform sampler2D mud_scan : filter_linear_mipmap, repeat_enable;
uniform sampler2D leaf_scan : filter_linear_mipmap, repeat_enable;
instance uniform bool mire_interior=true;
varying vec4 bank; // litter mask, shelter, undeformed height and clay roughness variation
varying vec4 outside_state;
varying vec4 scan_uv;
varying vec4 reflected_clip;
varying vec3 absorption;
varying vec3 scatter;
varying vec3 clay_tint;
varying float sediment;

const mat2 MUD_UV=mat2(vec2(0.922,0.387),vec2(-0.387,0.922));
const mat2 LEAF_UV=mat2(vec2(0.81,-0.586),vec2(0.586,0.81));

void vertex() {
	loc=VERTEX.xz;
	vec2 uv=loc/PATCH+0.5;
	float bed=VERTEX.y-level;
	vec4 land=vec4(-NORMAL.xz/max(0.001,NORMAL.y),bed,0.0);
	vec3 lake=vec3(level,max(0.0,-bed),0.0);
	bool active_tile=dynamic_fields && mire_interior;
	if (active_tile) {
		land=textureLod(land_cache,uv,0.0);
		lake=sample_water(loc,uv,land.b+level);
	} else {
		if (soil_only) {
			vec2 track=textureLod(ground_state,uv,0.0).rg;
			land.ba+=track;
		}
	}
	float depth=max(0.0,lake.x-level-land.b)*smoothstep(0.0001,0.0025,lake.y);
	VERTEX.y=level+land.b+depth;
	outside_state=vec4(land.rgb,active_tile ? 2.0+land.a : land.a);
#ifdef MIRE_SKY_PROBE
	sky_diffuse=mire_irradiance(normalize(MODEL_NORMAL_MATRIX*vec3(-land.x,1.0,-land.y)));
#endif
	float wet=max(1.0-smoothstep(0.003,0.16,land.b+0.024*(UV2.x-0.5)),land.a*0.85);
	wet=soil_wetness(wet,depth,land.a);
	float blend=smoothstep(0.52,0.74,UV2.x+land.b*1.35-land.a*0.70);
	float shelter=UV2.y-min(depth,0.25)*0.44+0.10*(1.0-smoothstep(0.014,0.10,depth))+(duckweed_cover-0.62)*0.48;
	float macro=textureLod(mud_scan,MUD_UV*loc/1.82,6.0).a;
	bank=vec4(UV2.x,shelter,bed,clamp((macro-0.34)*0.50,-0.045,0.080));
	clay_tint=mix(vec3(0.91,0.89,0.81),vec3(0.32,0.34,0.29),wet)*mix(0.85,1.04,UV2.y);
	clay_tint*=mix(vec3(1.209,0.969,0.653),vec3(1.564,0.896,0.344),blend);
	vec3 eye=normalize(transpose(mat3(MODEL_MATRIX))*(CAMERA_POSITION_WORLD-(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz));
	vec2 bottom=loc-eye.xz*min(depth,0.38)*0.66;
	scan_uv=vec4(MUD_UV*bottom/1.82,LEAF_UV*bottom/2.44+vec2(0.3,0.11));
	float path=depth/max(0.66,sqrt(1.0-(1.0-eye.y*eye.y)*0.563));
	sediment=lake.b;
	absorption=exp(-path*(vec3(9.2,14.0,23.0)+sediment*30.0));
	scatter=mix(vec3(0.010,0.014,0.008),vec3(0.090,0.054,0.022),sediment)*(1.0-absorption);
	if (has_bank_reflection) { reflected_clip=mirror_projection*MODEL_MATRIX*vec4(loc.x,level,loc.y,1.0); }
}

void fragment() {
	vec2 uv=loc/PATCH+0.5;
	vec4 land=outside_state;
	vec4 fluid=vec4(0.0,0.0,0.0,smoothstep(0.0001,0.0025,-land.b));
	if (outside_state.a>1.5) {
		land=textureLod(land_cache,uv,0.0);
		fluid=textureLod(pond_cache,uv,0.0);
	}
	float blend=smoothstep(0.50,0.72,bank.x+land.b*1.35-land.a*0.70);
	vec2 mdx=dFdx(scan_uv.xy),mdy=dFdy(scan_uv.xy),ldx=dFdx(scan_uv.zw),ldy=dFdy(scan_uv.zw);
	vec4 scan=vec4(0.0);
	if (blend<1.0) { scan=textureGrad(mud_scan,scan_uv.xy,mdx,mdy); }
	if (blend>0.0) { scan=mix(scan,textureGrad(leaf_scan,scan_uv.zw,ldx,ldy),blend); }
	float y=scan.b;
	float cavity=land.a*smoothstep(0.003,0.055,bank.z-land.b);
	vec3 soil=y*y*clay_tint*(1.0-0.24*cavity);
	float wet_rough=clamp(0.104+0.42*scan.a+(y-0.28)*0.13+bank.w,0.12,0.55);
	float dry_rough=mix(0.620+0.390*wet_rough+0.524*y,0.857-0.055*y,blend);
	float relative_height=fluid.b/max(0.001,fluid.a)-land.b;
	float depth=max(0.0,relative_height)*fluid.a;
	float water=smoothstep(-0.001,0.006,relative_height-(scan.a-0.42)*0.012)*fluid.a;
	vec2 slope=land.rg*(1.0+0.50*land.a)-(scan.rg*2.0-1.0)*mix(1.06,0.48,land.a);
	float wet=max(1.0-smoothstep(0.003,0.16,land.b+0.024*(bank.x-0.5)),land.a*0.85);
	wet=soil_wetness(wet,depth,land.a);
	float rough=mix(dry_rough,wet_rough,wet);
	vec3 color=soil;
	float spec=mix(0.49,0.354,water);
	vec4 mirror=vec4(0.0);
	if (water>0.001) {
		vec3 air=texture(breeze,loc*0.82+vec2(-0.018,0.027)*TIME).rgb;
		vec2 chop=fluid.rg+(air.rg-0.5)*wind*mix(0.055,0.23,air.b)*smoothstep(0.0,0.06,depth);
		slope=mix(slope,chop,water);
		color=mix(soil,soil*absorption+scatter,water);
		rough=mix(rough,0.052+0.04*air.b+0.06*sediment+min(0.044,0.30*dot(chop,chop)),water);
		float raft=smoothstep(0.65,0.74,bank.y+(air.b-0.5)*0.055)*step(0.001,duckweed_cover);
		float cover=0.0;
		if (raft>0.001) {
			vec4 weed=texture(fronds,loc/0.22+(air.rg-0.5)*0.033);
			cover=weed.a*raft*water*(1.0-smoothstep(0.12,0.65,sediment));
			color=mix(color,weed.rgb*vec3(0.70,0.85,0.40),cover);
			rough=mix(rough,0.57,cover);
			spec=mix(spec,0.42,cover);
		}
		if (has_bank_reflection) {
			vec2 coord=reflected_clip.xy/max(0.001,reflected_clip.w)*vec2(0.5,-0.5)+0.5;
			vec2 distort=vec2(dot(chop,vec2(0.88,0.47)),dot(chop,vec2(-0.47,0.88)));
			coord+=distort*min(0.034,0.072/max(1.0,reflected_clip.w));
			vec2 margin=min(coord,1.0-coord);
			float w=smoothstep(0.0,0.035,min(margin.x,margin.y))*water*(1.0-cover)*step(0.01,reflected_clip.w);
			mirror=vec4(texture(bank_reflection,coord).rgb,w);
		}
	}
	NORMAL=normalize(mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX*vec3(-slope.x,1.0,-slope.y));
	ALBEDO=color;
	ROUGHNESS=rough;
	SPECULAR=spec;
	float ao=mix((0.84+0.16*scan.a)*(1.0-0.43*cavity),1.0,water);
#ifdef MIRE_SKY_PROBE
	vec3 world_reflection=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
	EMISSION=mire_indirect(world_reflection,max(0.0,dot(NORMAL,VIEW)),color,rough,spec,ao,mirror);
#else
	RADIANCE=mirror;
	AO=ao;
#endif
}
