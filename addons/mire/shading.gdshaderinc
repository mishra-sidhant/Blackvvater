float ground_at(vec2 xy) {
	float b=bed_height(textureLod(basin,xy/basin_span+0.5,0.0).rg);
	if(dynamic_fields || soil_only) b+=textureLod(ground_state,xy/PATCH+0.5,0.0).r;
	return b;
}
float wave_offset(vec2 uv,float fallback) {
	vec4 q=textureLod(water_state,uv,0.0);
	return mix(fallback,q.r/max(0.001,q.a),smoothstep(0.03,0.30,q.a));
}

// Recover the local XZ slope from the screen-space variation of a sampled height.
vec2 screen_slope(float height, vec2 dx, vec2 dy, float determinant) {
	vec2 dh=vec2(dFdx(height),dFdy(height));
	return vec2(dy.y*dh.x-dx.y*dh.y,dx.x*dh.y-dy.x*dh.x)/determinant;
}

float isotropic_lod(vec2 uv, float scale) {
	vec2 dx=dFdx(uv), dy=dFdy(uv);
	return max(0.0,0.5*log2(max(1e-12,max(dot(dx,dx),dot(dy,dy))*scale*scale)));
}

void fragment() {
	vec2 uv = loc/PATCH+0.5;
	vec4 base = textureLod(basin,loc/basin_span+0.5,0.0);
	vec2 track = vec2(0.0);
	if (dynamic_fields || soil_only) { track = textureLod(ground_state,uv,0.0).rg; }
	float bed = bed_height(base.rg)+track.x;
	vec3 lake = sample_water(loc,uv,bed);
	float depth = max(0.0,lake.x-bed)*smoothstep(0.0001,0.0025,lake.y);
	float wet = 1.0-smoothstep(0.003,0.16,bed-level+0.024*(base.b-0.5));
	wet = max(wet,track.y*0.85);
	wet = soil_wetness(wet,depth,track.y);
	vec3 eye = normalize(transpose(mat3(MODEL_MATRIX))*mat3(INV_VIEW_MATRIX)*VIEW);
	vec2 seabed = loc - eye.xz*min(depth,0.38)*0.66;
	vec2 silt_uv = mat2(vec2(0.922,0.387),vec2(-0.387,0.922))*seabed/1.82;
	vec2 leaf_uv = mat2(vec2(0.81,-0.586),vec2(0.586,0.81))*seabed/2.44+vec2(0.3,0.11);
	float litter_mask = base.b + (bed-level)*1.35 - track.y*0.70;
	vec4 silt, litter;
	vec3 soil;
	float litter_weight;
	if (economy_surface) {
		// Coherent regions use just one color and packed normal/roughness/height pair.
		float silt_lod=isotropic_lod(silt_uv,float(textureSize(silt_surface,0).x));
		float leaf_lod=isotropic_lod(leaf_uv,float(textureSize(litter_surface,0).x));
		litter_weight=smoothstep(0.52,0.74,litter_mask);
		silt=vec4(0.5);
		litter=vec4(0.5);
		vec3 mud=vec3(0.0), leaves=vec3(0.0);
		if (litter_weight<1.0) {
			silt=textureLod(silt_surface,silt_uv,silt_lod);
			mud=textureLod(silt_color,silt_uv,silt_lod).rgb;
		}
		if (litter_weight>0.0) {
			litter=textureLod(litter_surface,leaf_uv,leaf_lod);
			leaves=textureLod(litter_color,leaf_uv,leaf_lod).rgb;
		}
		soil=mix(mud,leaves,litter_weight);
	} else {
		silt=texture(silt_surface,silt_uv);
		litter=texture(litter_surface,leaf_uv);
		litter_weight=smoothstep(0.42,0.82,litter_mask+(litter.a-silt.a)*0.36);
		soil=mix(texture(silt_color,silt_uv).rgb,texture(litter_color,leaf_uv).rgb,litter_weight);
	}
	float lumps = mix(silt.a,litter.a,litter_weight);
	float local_depth = depth-(lumps-0.46)*0.015;
	float water = smoothstep(-0.001,0.007,local_depth)*smoothstep(0.00015,0.003,lake.y);
	soil *= mix(vec3(0.91,0.89,0.81),vec3(0.32,0.34,0.29),wet)*mix(0.85,1.04,base.a);
	float path = depth/max(0.66,sqrt(1.0-(1.0-eye.y*eye.y)*0.563));
	vec3 transmission = exp(-path*(vec3(9.2,14.0,23.0)+lake.b*30.0));
	vec3 tannin = mix(vec3(0.010,0.014,0.008),vec3(0.090,0.054,0.022),lake.b);
	vec3 pond = soil*transmission+tannin*(1.0-transmission);
	vec2 n1 = silt.rg*2.0-1.0, n2 = litter.rg*2.0-1.0;
	n1 = mat2(vec2(0.922,-0.387),vec2(0.387,0.922))*n1;
	n2 = mat2(vec2(0.81,0.586),vec2(-0.586,0.81))*n2;
	vec2 soil_slope, measured_water_slope=vec2(0.0);
	if(economy_surface) {
		vec2 dx=dFdx(loc), dy=dFdy(loc);
		float det = dx.x*dy.y-dx.y*dy.x;
		det=(det<0.0?-1.0:1.0)*max(abs(det),1e-12);
		soil_slope=clamp(screen_slope(bed,dx,dy,det),vec2(-4.0),vec2(4.0));
		measured_water_slope=clamp(screen_slope(lake.x,dx,dy,det),vec2(-0.8),vec2(0.8))*smoothstep(0.002,0.012,depth);
	} else {
		vec2 e=vec2(0.022,0.0);
		soil_slope=vec2(ground_at(loc+e)-ground_at(loc-e),ground_at(loc+e.yx)-ground_at(loc-e.yx))/(2.0*e.x);
	}
	soil_slope -= mix(n1,n2,litter_weight)*mix(0.90,0.42,track.y);
	vec2 wuv = loc*0.82;
	vec3 air = texture(breeze,wuv+vec2(-0.018,0.027)*TIME).rgb;
	vec2 crosswind=vec2(0.5);
	if (!economy_surface) {
		crosswind=texture(breeze,mat2(vec2(0.74,0.67),vec2(-0.67,0.74))*wuv*1.61-vec2(0.022,0.012)*TIME).gr;
	}
	vec2 chop = ((air.rg-0.5)+(crosswind-0.5)*0.50)*wind*mix(0.055,0.23,air.b)*smoothstep(0.0,0.06,depth);
	vec2 water_slope=chop+measured_water_slope;
	if(!economy_surface && dynamic_fields && water>0.001) {
		vec2 du=vec2(0.72/float(textureSize(water_state,0).x),0.0);
		vec2 dh=vec2(wave_offset(uv+du,lake.x-level)-wave_offset(uv-du,lake.x-level),
			wave_offset(uv+du.yx,lake.x-level)-wave_offset(uv-du.yx,lake.x-level));
		water_slope+=clamp(dh/(2.0*PATCH*du.x),vec2(-0.8),vec2(0.8));
	}
	if(rings_active && water>0.01) {
		for(int i=0;i<6;i++) {
			vec4 ring=micro_rings[i];
			float age=ring_clock-ring.z;
			vec2 delta=loc-ring.xy;
			float r=length(delta);
			float front=r-age*0.47;
			if(age>=0.0 && age<2.2 && abs(front+0.035)<0.18) {
				float envelope=exp(-pow((front+0.035)/0.072,2.0)-age*1.15);
				float band=sin(front*119.0+front*front*72.0);
				water_slope+=delta/max(0.012,r)*band*envelope*ring.w*0.17*smoothstep(0.0,0.10,age);
			}
		}
	}
	// Individual fronds collect where the shallow bed and the shelter mask coincide.
	float shelter = base.a + (air.b-0.5)*0.055 - min(depth,0.25)*0.44 + 0.10*(1.0-smoothstep(0.014,0.10,depth));
	float raft = smoothstep(0.65,0.74,shelter+(duckweed_cover-0.62)*0.48)*step(0.001,duckweed_cover);
	vec2 weed_uv=loc/0.22+(air.rg-0.5)*0.033;
	vec4 weed=vec4(0.0);
	if (economy_surface) {
		float weed_lod=isotropic_lod(weed_uv,float(textureSize(fronds,0).x));
		if (raft*water>0.001) { weed=textureLod(fronds,weed_uv,weed_lod); }
	} else {
		weed=texture(fronds,weed_uv);
	}
	float cover = weed.a*raft*water*(1.0-smoothstep(0.12,0.65,lake.b));
	vec3 surface_normal = normalize(vec3(-mix(soil_slope.x,water_slope.x,water),1.0,-mix(soil_slope.y,water_slope.y,water)));
	NORMAL = normalize(mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX*surface_normal);
	RADIANCE=vec4(0.0);
	if(has_bank_reflection && water>0.01) {
		vec4 clip=mirror_projection*MODEL_MATRIX*vec4(loc.x,lake.x,loc.y,1.0);
		vec2 coord=clip.xy/max(0.001,clip.w)*vec2(0.5,-0.5)+0.5;
		vec2 distort=vec2(dot(water_slope,vec2(0.88,0.47)),dot(water_slope,vec2(-0.47,0.88)));
		coord+=distort*min(0.13,0.26/max(1.0,clip.w));
		vec2 margin=min(coord,1.0-coord);
		float weight=smoothstep(0.0,0.035,min(margin.x,margin.y))*water*(1.0-cover)*step(0.01,clip.w);
		RADIANCE=vec4(texture(bank_reflection,coord).rgb,weight);
	}
	ALBEDO = mix(mix(soil,pond,water),weed.rgb*vec3(0.70,0.85,0.40),cover);
	float dry_rough = clamp(mix(silt.b,litter.b,litter_weight)*0.72+0.19,0.34,0.98);
	float mud_rough = mix(dry_rough,clamp(dry_rough*0.32+(lumps-0.5)*0.29,0.095,0.44),wet);
	ROUGHNESS = mix(mix(mud_rough,0.052+0.040*air.b+0.06*lake.b,water),0.57,cover);
	SPECULAR = mix(mix(0.49,0.354,water),0.42,cover);
	AO = mix(0.78+0.22*lumps,1.0,water);
}
