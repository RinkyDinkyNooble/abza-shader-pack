//     _________      __        __     ___       __     __________      ________        ______        __           
//    /  _____  \    |  |      |  |   |   \     |  |   |   _____  \    |__    __|      /  __  \      |  |          
//   /  /     \__\   |  |      |  |   |    \    |  |   |  |     \  \      |  |        /  /  \  \     |  |          
//  |  |             |  |      |  |   |  |  \   |  |   |  |      |  |     |  |       /  /    \  \    |  |          
//   \  \______      |  |      |  |   |  |\  \  |  |   |  |      |  |     |  |      |  |______|  |   |  |          
//    \______  \     |  |      |  |   |  | \  \ |  |   |  |      |  |     |  |      |   ______   |   |  |          
//           \  \    |  |      |  |   |  |  \  \|  |   |  |      |  |     |  |      |  |      |  |   |  |          
//  ___       |  |   |  |      |  |   |  |   \  |  |   |  |      |  |     |  |      |  |      |  |   |  |          
//  \  \_____/  /     \  \____/  /    |  |    \    |   |  |_____/  /    __|  |__    |  |      |  |   |  |_________ 
//   \_________/       \________/     |__|     \___|   |__________/    |________|   |__|      |__|   |____________|
//
//  General Public License v3.0. Copyright (C) 2026 GeForceLegend.
//  https://github.com/GeForceLegend/Sundial-Lite
//  https://www.gnu.org/licenses/gpl-3.0.en.html
//
//  Transparent blending and common fog; Volumetric light and fog
//

#extension GL_ARB_gpu_shader5 : enable

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 texBuffer0;
layout(location = 1) out vec4 texBuffer3;

in vec2 texcoord;

#define REFRACTION_STRENGTH 1.0 // [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.2 1.3 1.4 1.5 1.6 1.7 1.8 1.9 2.0 2.2 2.4 2.6 2.8 3.0 3.2 3.4 3.6 3.8 4.0 4.2 4.4 4.6 4.8 5.0 5.5 6.0 6.5 7.0 7.5 8.0 9.5 10.0 11.0 12.0 13.0 14.0 15.0 16.0 17.0 18.0 19.0 20.0]
#define REFRACTION_EDGE_FADE 0.5 // [0.05 0.1 0.15 0.2 0.25 0.3 0.35 0.4 0.45 0.5 0.55 0.6 0.65 0.7 0.75 0.8 0.85 0.9 0.95 1.0]

#include "/abza/sky/VolumetricSettings.glsl"

#include "/settings/CloudSettings.glsl"
#include "/settings/GlobalSettings.glsl"

#ifdef SHADOW_AND_SKY
    in vec3 skyColorUp;
#else
    const vec3 skyColorUp = vec3(0.0);
#endif

#include "/libs/Uniform.glsl"
#include "/libs/Common.glsl"
#include "/libs/Atmosphere.glsl"
#include "/libs/Cloud.glsl"
#include "/libs/GbufferData.glsl"
#include "/abza/reflections/MetalTint.glsl"
#include "/abza/lighting/NightLight.glsl"
#include "/abza/lighting/Sheen.glsl"
#define ABZA_BEAM_SURFACES
#include "/abza/lighting/Lamps.glsl"
#include "/libs/Shadow.glsl"
#ifdef ABZA_FAR_TERRAIN
    #include "/abza/far/FarShadow.glsl"
#endif
#include "/abza/sky/AirFog.glsl"
#define ABZA_SKY_REFLECTION_FOG
#include "/abza/liquids/WaterBehind.glsl"
#include "/abza/sky/VolumetricLight.glsl"
#include "/abza/sky/BeamAir.glsl"
#include "/abza/lighting/BeamRain.glsl"

#ifdef THE_END
    #include "/libs/Galaxy.glsl"
#endif

// The points a pixel shows, in view space: on the solid surface at a screen coordinate, and on the nearest one. depth: the
// depth buffer's there; returned with 1 added to the far terrain's (Voxy's), where the chunk terrain drew nothing
vec3 abzaSolidPoint(vec2 coord, inout float depth) {
    vec3 viewPos;
    #ifdef LOD
        if (depth == 1.0) {
            depth = getLodDepthSolid(coord);
            viewPos = screenToViewPosLod(coord, depth);
            depth += 1.0;
        } else
    #endif
    {
        viewPos = screenToViewPos(coord, depth);
    }
    return viewPos;
}

vec3 abzaFrontPoint(vec2 coord, inout float depth) {
    vec3 viewPos;
    #ifdef LOD
        if (depth == 1.0) {
            depth = getLodDepthWater(coord);
            viewPos = screenToViewPosLod(coord, depth);
            depth += 1.0;
        } else
    #endif
    {
        viewPos = screenToViewPos(coord, depth);
    }
    return viewPos;
}

// Whether a depth with the far terrain's 1 added is the sky's
bool abzaIsSky(float depth) {
    return depth - float(depth > 1.0) >= 0.999999;
}

// The pixel's nearest surface where that is a translucent one. data: what it is; pos: relative to the camera; weather: there;
// dir: the camera's ray to it; blocks: its distance from the eye; normal: in world space; LdotH: of dir and that normal
struct AbzaFront {
    GbufferData data;
    vec3 pos;
    float weather;
    vec3 dir;
    float blocks;
    vec3 normal;
    float LdotH;
    bool isWater;
    bool isParticle;
};

// The solid surface or the sky seen through it: its colour, its place relative to the eye and its depth (abzaSolidPoint)
struct AbzaBehind {
    vec3 color;
    vec3 fromEye;
    float depth;
};

// Where on screen the light through a translucent surface comes from: refracted by its normals, blurred by its roughness,
// and held back near the screen's edge. viewPos: the solid point straight behind it; solidDistanceInv: 1 over its distance
vec2 abzaRefractedCoord(AbzaFront front, vec3 viewPos, float solidDistanceInv) {
    #ifdef DEPTH_RELATIVE_REFRACTION
        float refractionStrength = REFRACTION_STRENGTH * 4e-2 * (1.0 - front.blocks * solidDistanceInv) * (1.0 + float(front.isWater));
    #else
        float refractionStrength = REFRACTION_STRENGTH * 4e-2 * clamp((1.0 - front.blocks * solidDistanceInv) / (front.blocks * solidDistanceInv + solidDistanceInv), 0.0, 1.0);
    #endif

    float roughness = 1.0 - front.data.smoothness;
    vec2 blueNoise = textureLod(noisetex, texcoord * screenSize / 64.0, 0.0).xy;
    vec2 randomOffset = vec2(cos(blueNoise.x * 2.0 * PI), sin(blueNoise.x * 2.0 * PI)) * blueNoise.y;
    float k = sqrt(1.5 * 1.5 - (1.0 - front.LdotH * front.LdotH));
    vec3 viewDir = viewPos * solidDistanceInv;
    vec3 refractDirection = normalize(
        viewDir - (front.LdotH + k) * front.data.normal +
        (dot(-front.data.geoNormal, viewDir) + k) * front.data.geoNormal * float(front.isWater || ABZA_THIN_GLASS) // Get this idea from zombye/spectrum, MIT Licence
    );
    vec2 refractionOffset = (refractDirection.xy - viewPos.xy / viewPos.z * refractDirection.z + roughness * randomOffset) * refractionStrength * screenEdge;
    refractionOffset.x *= screenSize.y * texelSize.x;
    vec2 screenEdgeIntersection = mix(texcoord, screenEdge - texcoord, clamp(refractionOffset * 1e+20, 0.0, 1.0)) / abs(refractionOffset);
    float screenEdgeLength = min(screenEdgeIntersection.x, screenEdgeIntersection.y);
    if (screenEdgeLength * (1.0 - REFRACTION_EDGE_FADE) < 1.0) {
        refractionOffset *= screenEdgeLength + pow2(REFRACTION_EDGE_FADE * screenEdgeLength) / (-1.0 + (1.0 - 2.0 * REFRACTION_EDGE_FADE) * screenEdgeLength);
    }
    return texcoord + refractionOffset;
}

// The fog of the Nether or the End over a stretch of a ray, and the End's stars where it ends in the sky
vec3 abzaDimensionFog(vec3 color, vec3 worldDir, float blocks, bool toSky) {
    #ifdef NETHER
        color = netherFogTotal(color, blocks);
    #elif defined THE_END
        color = endFogTotal(color, blocks);
        if (toSky) {
            color += endStars(worldDir);
            #ifdef END_FLASH
                color += endFlashDisc(worldDir, shadowDirection, vec3(300.0));
            #endif
        }
    #endif
    return color;
}

// What lies behind a translucent surface: that liquid behind a liquid's surface, or air where the camera is in it; behind
// other surfaces what the camera is in, unless gbuffers_water found a dry place there
int abzaMediumBehind(AbzaFront front, int eyeMedium) {
    if (front.isWater) {
        int liquid = abzaSurfaceLiquid(ivec2(gl_FragCoord.st));
        return liquid == eyeMedium ? ABZA_MEDIUM_AIR : liquid;
    }
    return front.data.materialID == MAT_DRY_GLASS ? ABZA_MEDIUM_AIR : eyeMedium;
}

// The fog of that medium between a translucent surface and what is seen through it. clouds: those on the ray (abzaRayCloud)
vec3 abzaBehindFog(AbzaBehind behind, AbzaFront front, int medium, vec3 clouds) {
    vec3 color = behind.color;
    vec3 worldDir = normalize(behind.fromEye);
    bool toSky = abzaIsSky(behind.depth);
    float blocks = toSky ? ABZA_SKY_BLOCKS : distance(behind.fromEye + gbufferModelViewInverse[3].xyz, front.pos);
    if (medium != ABZA_MEDIUM_AIR) {
        return abzaMediumFog(color, medium, worldDir, blocks, skyColorUp, front.data.lightmap.y, front.weather);
    }
    if (!front.isWater) {
        color = abzaWaterBehindFog(color, ivec2(gl_FragCoord.st), texcoord, worldDir, skyColorUp, front.blocks, blocks);
    }
    #if defined NETHER || defined THE_END
        return abzaDimensionFog(color, worldDir, blocks, toSky);
    #else
        vec2 cloudsBehind = vec2(clouds.z * abzaCloudShare(clouds.xy, front.blocks + blocks), clouds.x - front.blocks);
        return abzaAirFog(
            color,
            AbzaAirStretch(front.pos, worldDir, blocks, toSky, toSky ? 1.0 : front.data.lightmap.y, 1.0, cloudsBehind),
            bayer64Temporal(gl_FragCoord.xy)
        );
    #endif
}

// The share of the light from behind that a translucent surface lets through, by what it reflects and its colour
vec3 abzaFrontTint(AbzaFront front, vec3 f0) {
    vec4 albedo = front.data.albedo;
    vec3 tint = vec3(0.0);
    if (!front.isParticle) {
        tint += front.data.smoothness * front.data.smoothness;
    }
    tint *= log2(max(1.0 - fresnel(front.LdotH, f0), 1e-30));
    float stain = 1.0;
    #if WATER_TYPE == 0
        stain = float(!front.isWater);
    #endif
    tint += sqrt(albedo.w * 1.5) * log2(clamp(albedo.rgb + 1e-5, 0.0, 1.0) * (1.0 - 0.5 * albedo.w * albedo.w)) * stain;
    return exp2(tint);
}

// The sun's or the moon's light on a translucent surface: its highlight, and on particles all of it. isFar: the far
// terrain's surface (Voxy's)
vec3 abzaFrontSunlight(AbzaFront front, vec3 f0, bool isFar) {
    vec3 light = vec3(0.0);
    #ifdef ABZA_SHADOWS
        float isParticle = float(front.isParticle);
        float NdotL = clamp(dot(front.normal, shadowDirection) + isParticle, 0.0, 1.0);
        if (NdotL > 0.0) {
            float smoothness = front.data.smoothness;
            float porosity = front.data.porosity;
            vec3 geoNormal = mat3(gbufferModelViewInverse) * front.data.geoNormal;
            vec3 shadow = vec3(1.0);
            vec3 subsurfaceScattering = vec3(float(porosity > 64.5 / 255.0));
            singleSampleShadow(front.pos, geoNormal, NdotL, smoothness, porosity, front.data.lightmap.y, front.weather, front.data.materialID == MAT_HAND, shadow, subsurfaceScattering);
            #ifdef ABZA_FAR_TERRAIN
                abzaFarShadow(
                    front.pos, geoNormal, NdotL, smoothness, porosity, front.data.lightmap.y, front.weather, fract(bayer64Temporal(gl_FragCoord.xy) + 0.381966),
                    vec3(1.0), vec3(float(porosity > 64.5 / 255.0)), shadow, subsurfaceScattering
                );
            #endif
            AbzaMaterial material = AbzaMaterial(smoothness, front.data.metalness, f0, vec3(1.0));
            light = shadow * ((1.0 - front.data.metalness) * front.data.albedo.rgb * front.data.albedo.w * isParticle +
                abzaSunHighlight(material, front.dir, shadowDirection, front.normal, NdotL, front.LdotH));
            light += subsurfaceScattering * (1.0 - front.data.metalness) * front.data.albedo.rgb * front.data.albedo.w * isParticle;
            #ifdef SHADOW_AND_SKY
                #ifdef CLOUD_SHADOW
                    #ifdef ABZA_FAR_NO_CLOUD_SHADOW
                        if (!isFar)
                    #endif
                    light *= cloudShadow(front.pos, shadowDirection);
                #endif
                light *= sunColor;
            #else
                light *= endFlashIntensity * vec3(0.5, 0.2, 0.8);
            #endif
            light *= abzaSunlight(front.weather);
        }
    #endif
    return light;
}

// A translucent surface's glow, and the light around on particles
vec3 abzaFrontGlow(AbzaFront front) {
    vec3 ambient = abzaBlockLight(front.data.lightmap.x, front.pos) + BASIC_LIGHT + abzaNightLight();
    #ifdef SHADOW_AND_SKY
        ambient += abzaLightCurve(front.data.lightmap.y, 0.75) * abzaSkyFill(skyColorUp, sunColor, ABZA_AMBIENT * SHADE_FILL, front.weather) *
            abzaSkyFillWeather(front.weather) * (1.0 - front.data.metalness);
    #endif
    return front.data.albedo.rgb * front.data.albedo.w * (front.data.emissive * PBR_BRIGHTNESS * PI + ambient * float(front.isParticle));
}

// What the pixel shows through its translucent surface, and that surface's own light without its reflection. behind: the solid
// surface straight behind it, at viewPos; frontDepth: the surface's depth (abzaFrontPoint); beforeClouds: the share of the
// surface that no clouds hide
vec3 abzaThroughFront(AbzaFront front, AbzaBehind behind, vec3 viewPos, float frontDepth, float beforeClouds, int eyeMedium, vec3 clouds) {
    if (!front.isParticle) {
        vec2 coord = abzaRefractedCoord(front, viewPos, inversesqrt(dot(behind.fromEye, behind.fromEye)));
        float depth = textureLod(depthtex1, coord, 0.0).r;
        vec3 target = abzaSolidPoint(coord, depth);
        if (frontDepth < depth) {
            behind.color = texelFetch(colortex3, ivec2(coord * screenSize), 0).rgb;
            behind.fromEye = mat3(gbufferModelViewInverse) * target;
            behind.depth = depth;
        }
    }

    vec3 f0 = vec3(0.04 - 0.02 * float(front.isWater));
    #ifdef LABPBR_F0
        f0 = mix(f0, vec3(front.data.metalness), step(0.001, front.data.metalness));
        front.data.metalness = step(229.5 / 255.0, front.data.metalness);
    #endif
    f0 = mix(f0, front.data.albedo.rgb, front.data.metalness);
    int medium = abzaMediumBehind(front, eyeMedium);
    if (medium == ABZA_MEDIUM_AIR) {
        // Below 0 from inside the water (fresnel)
        f0 -= 0.04 * float(front.isWater && isEyeInWater == 1);
    }

    vec3 color = mix(behind.color, abzaBehindFog(behind, front, medium, clouds), vec3(beforeClouds));
    color *= mix(vec3(1.0), abzaFrontTint(front, f0), vec3(beforeClouds));
    color += abzaFrontGlow(front);
    color += abzaFrontSunlight(front, f0, frontDepth > 1.0);
    #ifdef ABZA_LAMPS
        color += abzaLampFrontLight(
            AbzaMaterial(front.data.smoothness, front.data.metalness, f0, vec3(1.0)),
            (1.0 - front.data.metalness) * front.data.albedo.rgb * (front.data.albedo.w * float(front.isParticle)), front.isParticle,
            front.data.porosity, front.pos, mat3(gbufferModelViewInverse) * front.data.geoNormal, front.normal, front.dir, front.data.materialID
        );
    #endif
    return color;
}

#if defined SHADOW_AND_SKY || defined END_FLASH
    #ifdef VOLUMETRIC_LIGHT
        #define ABZA_MARCHED_LIGHT

        // The light and fog of the march along a view ray, over what lies behind them: the half-resolution march's, or one
        // of this pixel's own where its texels end on other surfaces
        vec3 abzaMarchedLight(vec3 color, AbzaMarchRay ray, vec3 viewDir) {
            #ifdef ABZA_HALF_RES_VL
                vec4 light;
                if (!abzaHalfResVL(ray.marchLength, light)) {
                    abzaMarchFarShadow(ray, texcoord, viewDir, bayer64Temporal(gl_FragCoord.xy));
                    light = abzaVolumetricLight(ray, bayer64Temporal(gl_FragCoord.xy), vec4(0.0, 0.0, 0.0, 1.0));
                }
                return color * light.a + light.rgb;
            #else
                return abzaVolumetricLight(ray, bayer64Temporal(gl_FragCoord.xy), vec4(color, 1.0)).rgb;
            #endif
        }
    #endif
#endif

// The rain and snow falling in front of everything. streak: what gbuffers_weather wrote, the light on it, below 0 for rain
vec3 abzaFallingRain(vec3 color, float streak) {
    #if defined SHADOW_AND_SKY || defined END_FLASH
        float lit = abs(streak);
        if (lit > 0.3) {
            float sunlightStrength = 2.0 * lit - 1.0;
            vec3 beamLight = vec3(0.0);
            #ifdef ABZA_LAMPS_SUN
                if (abzaBeamsShine()) {
                    sunlightStrength = abzaUnpackRainLight(lit, beamLight);
                }
            #endif
            float rainSunlight = (1.0 - (1.0 - exp2(-RF_DENSITY * 4.0)) * weatherStrength) * 9.5 * SUNLIGHT_BRIGHTNESS;
            vec3 weatherLight = sunlightStrength * rainSunlight * sunColor + skyColorUp * abzaSkyFillWeather(weatherStrength) + beamLight;
            float weatherBlendWeight = clamp(streak * 1e+10, 0.0, 1.0) * 0.95 + 0.05;
            color = mix(color, weatherLight, weatherBlendWeight);
        }
    #endif
    return color;
}

void main() {
    ivec2 texel = ivec2(gl_FragCoord.st);
    GbufferData gbufferData = getGbufferData(texel, texcoord);
    float frontDepth = textureLod(depthtex0, texcoord, 0.0).r;
    float solidDepth = gbufferData.depth;
    vec3 solidViewPos = abzaSolidPoint(texcoord, solidDepth);
    vec3 frontViewPos = abzaFrontPoint(texcoord, frontDepth);

    vec3 solidFromEye = mat3(gbufferModelViewInverse) * solidViewPos;
    vec3 eyeDir = solidFromEye * inversesqrt(dot(solidFromEye, solidFromEye));
    float frontBlocks = length(frontViewPos);
    bool frontIsSky = abzaIsSky(frontDepth);
    int eyeMedium = abzaEyeMedium();
    // The clouds on the view ray: their mean and first-hit distances and cover
    vec3 clouds = vec3(-1.0, -1.0, 0.0);
    #ifdef ABZA_WORLD_FOG
        if (abzaWorldFogStart()) {
            clouds = abzaRayCloud();
        }
    #endif

    // rgb: the solid surfaces and the sky with their clouds; a: the share of a translucent surface no clouds hide
    vec4 sceneColor = texelFetch(colortex3, texel, 0);
    vec3 color = sceneColor.rgb;
    float reflectionShare = 1.0;
    if (frontDepth < solidDepth) {
        AbzaFront front;
        front.data = gbufferData;
        front.pos = eyeDir * frontBlocks + gbufferModelViewInverse[3].xyz;
        front.weather = abzaWeatherAt(front.pos);
        front.dir = eyeDir;
        front.blocks = frontBlocks;
        front.normal = normalize(mat3(gbufferModelViewInverse) * gbufferData.normal);
        front.LdotH = clamp(dot(-front.normal, eyeDir), 0.0, 1.0);
        front.isWater = gbufferData.materialID == MAT_WATER;
        front.isParticle = gbufferData.materialID == MAT_PARTICLE;
        color = abzaThroughFront(front, AbzaBehind(color, solidFromEye, solidDepth), solidViewPos, frontDepth, sceneColor.a, eyeMedium, clouds);
        reflectionShare = sceneColor.a;
    }

    // Composite0 divided a metal's albedo tint out before the reflection filter
    vec4 reflectionData = texelFetch(colortex4, texel, 0);
    color += reflectionData.rgb * abzaMetalTint(gbufferData) * reflectionShare;

    // The fog before the nearest surface
    float eyeSkyLight = eyeBrightnessSmooth.y / 240.0;
    float fogBlocks = frontIsSky ? ABZA_SKY_BLOCKS : frontBlocks;
    if (eyeMedium != ABZA_MEDIUM_AIR) {
        // (as far as it reaches: not into a dry room behind clear glass, where blindness alone goes on)
        float blocks = min(fogBlocks, abzaEyeWaterReach(texel));
        color *= airAbsorption(fogBlocks - blocks);
        color = abzaMediumFog(color, eyeMedium, eyeDir, blocks, skyColorUp, eyeSkyLight, weatherStrength);
    } else {
        #if defined NETHER || defined THE_END
            color = abzaDimensionFog(color, eyeDir, fogBlocks, frontIsSky);
        #else
            vec2 cloudsBefore = vec2(clouds.z * abzaCloudShare(clouds.xy, frontIsSky ? 1.0e6 : frontBlocks), clouds.x);
            color = abzaEyeAirFog(
                color,
                AbzaAirStretch(gbufferModelViewInverse[3].xyz, eyeDir, frontBlocks, frontIsSky, frontIsSky ? 1.0 : eyeSkyLight, 1.0, cloudsBefore),
                gbufferData.lightmap.y
            );
        #endif
    }
    #ifdef ABZA_MARCHED_LIGHT
        if (eyeMedium < ABZA_MEDIUM_LIQUID) {
            AbzaMarchRay ray = abzaMarchRay(texel, eyeDir, frontBlocks, frontIsSky, gbufferData.lightmap.y, clouds);
            color = abzaMarchedLight(color, ray, frontViewPos / frontBlocks);
        }
    #endif
    #ifdef ABZA_LAMPS_SUN
        if (isEyeInWater <= 1 && abzaLampCount() > 0) {
            float beamBlocks = isEyeInWater == 1 ? min(fogBlocks, abzaEyeWaterReach(texel)) : fogBlocks;
            color += abzaBeamsInAir(eyeDir, beamBlocks, frontIsSky ? 1.0 : gbufferData.lightmap.y, blueNoiseTemporal(texcoord).xy);
        }
    #endif
    color = abzaFallingRain(color, reflectionData.w * 2.5 - 1.5);

    texBuffer0 = vec4(0.0, 0.0, gbufferData.materialID / 255.0 + 0.1 / 255.0, reflectionData.w);
    texBuffer3 = vec4(color, gbufferData.parallaxOffset - float(gbufferData.materialID == MAT_END_PORTAL));
}

/* DRAWBUFFERS:03 */

#define ABZA_NAN_PASS 17
#define ABZA_NAN_OUTPUTS abzaNanBad(texBuffer0) || abzaNanBad(texBuffer3)
#include "/abza/debug/NanDebugMain.glsl"
