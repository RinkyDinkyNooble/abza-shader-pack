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
//  Gbuffer for translucent terrain
//

#extension GL_ARB_gpu_shader5 : enable

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 gbufferData0;
layout(location = 1) out vec4 gbufferData1;
layout(location = 2) out vec4 gbufferData2;
layout(location = 3) out vec4 abzaWaterBehind;

in vec4 color;
in vec4 texlmcoord;
in vec3 viewPos;

flat in int materialID;

#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/GbufferData.glsl"
#include "/libs/Common.glsl"
#include "/libs/Water.glsl"
#include "/abza/liquids/WaterWaves.glsl"
#include "/libs/PhysicsOcean.glsl"
#include "/libs/Parallax.glsl"
#define ABZA_WATER_BEHIND_WRITE
#include "/abza/liquids/WaterBehind.glsl"
#include "/abza/liquids/RainCover.glsl"
#include "/abza/materials/GbufferSurface.glsl"
#include "/abza/materials/MaterialClass.glsl"
#define ABZA_LIQUID_SURFACES
#include "/abza/liquids/Fluids.glsl"

#ifdef PHYSICS_OCEAN
    in vec3 physics_localPosition;
    in float physics_localWaviness;
#endif

void main() {
    #ifdef PHYSICS_OCEAN
        WavePixelData physics_waveData = physics_wavePixel(physics_localPosition.xz, physics_localWaviness, physics_iterationsNormal, physics_gameTime);
    #endif
    #ifdef PHYSICS_OCEAN_V3
        PhysicsOceanData ocean = physics_oceanFragment();
    #endif
    GbufferData rawData;
    vec2 texcoord = texlmcoord.st;
    vec4 albedoData = texture(gtexture, texcoord, mipBias);

    vec2 texGradX = dFdx(texlmcoord.st);
    vec2 texGradY = dFdy(texlmcoord.st);
    vec2 textureScale;
    mat3 tbnMatrix = calcTbnMatrix(texGradX, texGradY, viewPos.xyz, textureScale);

    rawData.albedo = albedoData * color;
    rawData.lightmap = texlmcoord.pq;
    rawData.normal = tbnMatrix[2];
    rawData.geoNormal = tbnMatrix[2];
    rawData.smoothness = 0.0;
    rawData.metalness = 0.0;
    rawData.porosity = 0.0;
    rawData.emissive = 0.0;
    rawData.materialID = MAT_DEFAULT + MAT_WATER * float(materialID == 8192 || materialID == 8194);
    int liquidSlot = abzaLiquidSlotOf(materialID);
    bool isLiquid = rawData.materialID == MAT_WATER;
    #ifdef COMPANION_FLUIDS
        if (liquidSlot > 0 && abzaFluidsReady()) {
            isLiquid = true;
            if (abzaLiquid(liquidSlot).look == ABZA_FLUID_LOOK_WATER) {
                rawData.materialID = MAT_WATER;
            }
        }
    #endif
    rawData.parallaxOffset = 0.0;
    rawData.depth = 0.0;

    #ifdef MC_SPECULAR_MAP
        vec4 specularData = textureLod(specular, texcoord, 0.0);
        SPECULAR_FORMAT(rawData, specularData);
        abzaMaterialClass(rawData, materialID, specularData);
    #else
        abzaMaterialClass(rawData, materialID, vec4(0.0));
    #endif

    float isEmissive = clamp(float(max(0, materialID) & 0x7000) - 16384.0, 0.0, 1.0);
    rawData.smoothness += step(rawData.smoothness, 1e-3) * (1.0 - isEmissive);

    #ifndef SPECULAR_EMISSIVE
        rawData.emissive = 0.0;
    #endif

    #ifdef HARDCODED_EMISSIVE
        rawData.emissive += step(rawData.emissive, 1e-3) * isEmissive;
    #endif

    #ifdef MOD_LIGHT_DETECTION
        if (texlmcoord.p > 0.99999) {
            rawData.emissive += step(rawData.emissive, 1e-3) * step(float(materialID), -0.5);
        }
    #endif

    #ifndef LABPBR_POROSITY
        rawData.porosity = 0.0;
    #endif

    float wetStrength = 0.0;
    vec3 mcPos = viewToWorldPos(viewPos) + cameraPosition;
    vec3 worldGeoNormal = mat3(gbufferModelViewInverse) * rawData.geoNormal;
    rawData.lightmap.y = abzaOpenSkyLight(rawData.lightmap.y, viewToWorldPos(viewPos), worldGeoNormal);
    vec4 liquidNormal = vec4(0.0, 0.0, 1.0, 0.0);
    if (liquidSlot > 0 && rawData.materialID != MAT_WATER) {
        liquidNormal = abzaLiquidSurface(rawData, materialID, mcPos, mat3(gbufferModelViewInverse) * tbnMatrix, texcoord);
    }
    float rain = abzaRainAt(viewToWorldPos(viewPos));
    // No puddles on molten and thick liquids
    if (rain > 0.0 && (liquidSlot == 0 || rawData.materialID == MAT_WATER)) {
        float outdoor = abzaRainOutdoor(clamp(15.0 * rawData.lightmap.y - 14.0, 0.0, 1.0), viewToWorldPos(viewPos), worldGeoNormal);
        if (rawData.materialID == MAT_WATER) {
            wetStrength = outdoor * clamp(abs(worldGeoNormal.y) * 10.0 - 0.1, 0.0, 1.0);
        }
        else {
            wetStrength = abzaPuddles(mcPos, worldGeoNormal.y, 0.0, outdoor, rain);
        }
        rawData.smoothness += (1.0 - rawData.smoothness) * wetStrength;
    }

    float viewDepthInv = inversesqrt(dot(viewPos.xyz, viewPos.xyz));
    #if defined PHYSICS_OCEAN_V3
        rawData.normal = mat3(gbufferModelView) * ocean.normal;
        rawData.normal = signI(dot(rawData.normal, rawData.geoNormal)) * rawData.normal;
        #if WATER_TYPE == 0
            rawData.albedo.rgb = color.rgb;
        #endif
    #elif defined PHYSICS_OCEAN
        #ifndef PHYSICS_OCEAN_V2
            physics_waveData.normal.xz *= 0.5;
        #endif
        rawData.normal = mat3(gbufferModelView) * physics_waveData.normal;
        rawData.normal = signI(dot(rawData.normal, rawData.geoNormal)) * rawData.normal;
        #if WATER_TYPE == 0
            rawData.albedo.rgb = color.rgb;
        #endif
    #else
        #ifdef MC_NORMAL_MAP
            vec4 normalData = texture(normals, texcoord);
        #else
            vec4 normalData = vec4(0.5, 0.5, 1.0, 1.0);
        #endif
        #if WATER_TYPE == 0
            float waveFootprint = abzaWaterFootprint(viewPos.xyz);
            if (rawData.materialID == MAT_WATER) {
                rawData.albedo.rgb = color.rgb;
                vec3 tangentDir = viewPos.xyz * tbnMatrix;
                rawData.normal = abzaWaterSurfaceWave(mcPos / 32.0, tangentDir, waveFootprint);
                abzaLiquidWater(rawData, liquidSlot);
                rawData.smoothness = 1.0;
                rawData.metalness = 0.0;
                rawData.porosity = 0.0;
                rawData.emissive = 0.0;
            }
            else
        #endif
        {
            #ifdef MC_NORMAL_MAP
                rawData.normal = NORMAL_FORMAT(normalData.xyz);
                rawData.normal.xy *= NORMAL_STRENGTH;
            #else
                rawData.normal = vec3(0.0, 0.0, 1.0);
            #endif
            if (liquidNormal.w > 0.5) {
                rawData.normal = liquidNormal.xyz;
            }
        }

        rawData.normal.xy += abzaRainRipples(mcPos, viewDepthInv).xy * wetStrength;
        rawData.normal = normalize(tbnMatrix * rawData.normal);
    #endif

    vec3 viewDir = viewPos.xyz * (-viewDepthInv);
    rawData.normal = abzaTowardViewer(rawData.normal, rawData.geoNormal, viewDir);
    rawData.normal = abzaFlattenedFar(rawData.normal, rawData.geoNormal, viewDir, viewDepthInv);
    #ifdef PHYSICS_OCEAN
        rawData.geoNormal = gbufferModelView[1].xyz;
        rawData.geoNormal *= signI(worldGeoNormal.y);
    #endif
    #ifdef TRANSLUCENT_LIGHT_DITHER
        rawData.lightmap =
            clamp(rawData.lightmap + blueNoiseTemporal(gl_FragCoord.st * texelSize).xy * 2.0 / 255.0 - 1.0 / 255.0, 0.0, 1.0) *
            clamp(rawData.lightmap * 500.0, 0.0, 1.0);
    #endif

    if (isEyeInWater == 1 && rawData.materialID == MAT_DEFAULT && abzaDryBehind(viewToWorldPos(viewPos), worldGeoNormal, mat3(gbufferModelViewInverse) * viewPos)) {
        rawData.materialID = MAT_DRY_GLASS;
    }

    packUpGbufferDataSolid(rawData, gbufferData0, gbufferData1, gbufferData2);
    abzaWaterBehind = abzaWaterBehindData(viewPos, rawData.lightmap.y, isLiquid, liquidSlot);
}

/* RENDERTARGETS: 0,1,2,15 */

#define ABZA_NAN_PASS 9
#define ABZA_NAN_OUTPUTS abzaNanBad(gbufferData0) || abzaNanBad(gbufferData1) || abzaNanBad(gbufferData2) || abzaNanBad(abzaWaterBehind)
#include "/abza/debug/NanDebugMain.glsl"
