//
//  ABZA Shader: the beams of flashlights in the air ("Sun-Style Flashlights", abza/lighting/Beam.glsl): in clear air, mist, the
//  fog of rain, the planets', the Nether's and the End's fog, and in water, each as the sun shines in it. The sun's march takes
//  a few steps over the whole view, between which a narrow beam would fall, and is kept from frame to frame, in which a beam
//  that swings would leave a trail. So this marches only the stretch of a view ray that lies in a beam, in Composite5, for every
//  pixel, and keeps nothing. Needs abza/sky/VolumetricLight.glsl and abza/lighting/Lamps.glsl
//

#ifndef ABZA_BEAM_AIR_GLSL
#define ABZA_BEAM_AIR_GLSL

#ifdef ABZA_LAMPS_SUN

// Places on the stretch at which the air is asked for, and points between two of them at which the light is
#define ABZA_BEAM_AIR_PLACES 4
#define ABZA_BEAM_AIR_POINTS 5

// What the air at a place does with light of 1, per block: what clear air scatters, and mist; and what it swallows
struct AbzaBeamAir {
    vec3 clear;
    vec3 mist;
    vec3 extinction;
};

// endLight: the sky light of the surface the ray ends on, toEnd blocks away; stretch: the blocks the place stands for, rise how
// much of them goes up or down
AbzaBeamAir abzaBeamAirAt(vec3 pos, float endLight, float toEnd, float stretch, float rise) {
    AbzaBeamAir air = AbzaBeamAir(vec3(0.0), vec3(0.0), abzaVLAbsorptionBeta());
    if (isEyeInWater == 1) {
        #ifdef VOLUMETRIC_LIGHT
            air.clear = waterScattering * (0.2 * WATER_VL_STRENGTH * VL_STRENGTH);
        #endif
        return air;
    }
    #ifdef VOLUMETRIC_LIGHT
        float height = clamp(exp(-(cameraPosition.y + WORLD_BASIC_HEIGHT) / 1200.0), 0.0, 1.0);
        air.clear = vec3(0.02 * VL_STRENGTH * NOON_VL_STRENGTH * height);
    #endif
    #if defined ABZA_WORLD_FOG && defined SHADOW_AND_SKY && defined VOLUMETRIC_LIGHT
        if (abzaWorldFogStart()) {
            vec4 land = abzaWorldFogLand(pos);
            vec4 place = abzaWorldFogPlace(pos, land.y, endLight, toEnd);
            #ifdef VOLUMETRIC_FOG
                float over;
                vec4 fog = abzaWorldFogDensity(pos, land, place.z, stretch, rise, over);
                air.mist += fog.rgb * abzaMistTint() * abzaWFTint;
                air.extinction += fog.a;
            #endif
            #ifdef ABZA_WORLD_AIR
                float weather = wetness * land.w;
                if (weather >= ABZA_WEATHER_LEAST) {
                    float rain = abzaRainExtinction(pos.y + cameraPosition.y, weather) * place.w;
                    air.mist += rain;
                    air.extinction += rain;
                }
            #endif
            return air;
        }
    #endif
    #if defined VOLUMETRIC_FOG && defined SHADOW_AND_SKY && defined VOLUMETRIC_LIGHT
        // (as much brighter than the clear air as Sundial's march has it)
        float density = abzaVolumetricFogDensity(pos) * height * VOLUMETRIC_FOG_DENSITY * VOLUMETRIC_FOG_NOON_DENSITY * mix(ABZA_MIST_DRY, ABZA_MIST_WET, abzaHumidity);
        air.mist += abzaMistTint() * (0.028 * density);
        air.extinction += 0.01 * density;
    #endif
    #ifdef ABZA_PLANET_FOG
        float planet = mix(ABZA_FOG_DENSITY_DRY, ABZA_FOG_DENSITY_WET, abzaHumidity) * PLANET_FOG_DENSITY * (1.0 + ABZA_FOG_RAIN * weatherStrength) *
            exp(-max(pos.y + cameraPosition.y - ABZA_FOG_BASE, 0.0) / ABZA_FOG_FALLOFF_SCALED);
        air.mist += abzaFogAlbedo() * (planet * PLANET_FOG_BRIGHTNESS);
        air.extinction += planet;
    #endif
    #ifdef NETHER
        air.mist += mix(vec3(1.0), pow(normalize(max(fogColor, vec3(1e-5))), vec3(2.2)), 0.5) * (0.01 * NETHER_FOG_DENSITY);
        air.extinction += 0.01 * NETHER_FOG_DENSITY;
    #elif defined THE_END
        air.mist += mix(vec3(1.0), vec3(0.5, 0.2, 0.8), 0.5) * (0.01 * END_FOG_DENSITY);
        air.extinction += 0.01 * END_FOG_DENSITY;
    #endif
    return air;
}

// The stretch of a view ray (blocks from origin, x to y) that lies in a beam and before blocks; false where none does
bool abzaBeamStretch(int row, vec3 origin, vec3 worldDir, float blocks, out vec2 stretch) {
    vec4 place = abzaLampsInfo[row];
    vec4 way = abzaLampsInfo[row + 1];
    vec3 from = origin - place.xyz;
    float fromDir = dot(from, worldDir);
    float fromFrom = dot(from, from);
    stretch = vec2(0.0);
    float root = fromDir * fromDir - fromFrom + place.w * place.w;
    if (root <= 0.0) {
        return false;
    }
    root = sqrt(root);
    vec2 reached = vec2(max(-fromDir - root, 0.0), min(root - fromDir, blocks));
    if (reached.y <= reached.x) {
        return false;
    }
    // Where the ray meets the cone's side: up to twice, and what lies between, before or behind is in the beam or isn't
    float dirWay = dot(worldDir, way.xyz);
    float fromWay = dot(from, way.xyz);
    float edge = way.w * way.w;
    float a = dirWay * dirWay - edge;
    float b = dirWay * fromWay - edge * fromDir;
    float c = fromWay * fromWay - edge * fromFrom;
    a = abs(a) < 1e-5 ? 1e-5 : a;
    float cut = b * b - a * c;
    vec2 cuts = reached.xx;
    if (cut > 0.0) {
        cut = sqrt(cut);
        cuts = clamp(vec2(-b - cut, -b + cut) / a, reached.x, reached.y);
        cuts = vec2(min(cuts.x, cuts.y), max(cuts.x, cuts.y));
    }
    vec3 middles = 0.5 * vec3(reached.x + cuts.x, cuts.x + cuts.y, cuts.y + reached.y);
    vec3 first = from + worldDir * middles.x;
    vec3 second = from + worldDir * middles.y;
    vec3 third = from + worldDir * middles.z;
    bvec3 lit = bvec3(
        cuts.x > reached.x && dot(first, way.xyz) > way.w * length(first),
        cuts.y > cuts.x && dot(second, way.xyz) > way.w * length(second),
        reached.y > cuts.y && dot(third, way.xyz) > way.w * length(third)
    );
    stretch.x = lit.x ? reached.x : lit.y ? cuts.x : cuts.y;
    stretch.y = lit.z ? reached.y : lit.y ? cuts.y : cuts.x;
    return (lit.x || lit.y || lit.z) && stretch.y > stretch.x;
}

// The light the beams bring to a view ray from the eye, up to the first surface, blocks away with sky light endLight. noise: 0 to 1
vec3 abzaBeamsInAir(vec3 worldDir, float blocks, float endLight, vec2 noise) {
    vec3 sum = vec3(0.0);
    vec3 origin = gbufferModelViewInverse[3].xyz;
    const float points = float(ABZA_BEAM_AIR_PLACES * ABZA_BEAM_AIR_POINTS);
    int rows = abzaLampCount() * 5;
    for (int row = 5; row <= rows; row += 5) {
        vec2 stretch;
        if (!abzaIsBeam(row) || !abzaBeamStretch(row, origin, worldDir, blocks, stretch)) {
            continue;
        }
        float width = stretch.y - stretch.x;
        for (int k = 0; k < ABZA_BEAM_AIR_PLACES; k++) {
            // (closer to each other near the eye)
            float placeShare = (float(k) + noise.y) / float(ABZA_BEAM_AIR_PLACES);
            float placeAt = stretch.x + width * placeShare * placeShare;
            float placeBlocks = 2.0 * width * placeShare / float(ABZA_BEAM_AIR_PLACES);
            #ifdef ABZA_WORLD_FOG
                abzaWFPick = fract(noise.x * 5.0 + float(k) * 0.618034);
            #endif
            AbzaBeamAir air = abzaBeamAirAt(origin + worldDir * placeAt, endLight, blocks - placeAt, placeBlocks, abs(worldDir.y) * placeBlocks);
            if (dot(air.clear + air.mist, vec3(1.0)) <= 0.0) {
                continue;
            }
            for (int i = 0; i < ABZA_BEAM_AIR_POINTS; i++) {
                float share = (float(k * ABZA_BEAM_AIR_POINTS + i) + noise.x) / points;
                float at = stretch.x + width * share * share;
                vec3 pos = origin + worldDir * at;
                AbzaLampHere here = abzaLampAt(row, pos);
                if (here.light.r + here.light.g + here.light.b <= 1e-6) {
                    continue;
                }
                abzaBeamStart(row, here.toLamp);
                float LdotV = dot(worldDir, here.toLamp);
                vec3 scattered = air.mist * (mix(miePhase(LdotV, 0.55, 0.3025), 0.08, 0.35) * 45.0);
                float way = at;
                if (isEyeInWater == 1) {
                    scattered += air.clear * rayleighPhase(LdotV);
                    way += length(here.fromLamp);
                } else {
                    scattered += air.clear * miePhase(LdotV, 0.6, 0.36);
                }
                sum += here.light * abzaBeamAirLight(pos) * scattered * exp(-air.extinction * way) * (2.0 * width * share / points);
            }
        }
    }
    // The noon sun's light on a surface is 9.5 times what the sun's march counts with
    return sum / 9.5;
}

#endif
#endif
