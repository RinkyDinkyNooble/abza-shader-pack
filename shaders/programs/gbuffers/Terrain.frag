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
//  Gbuffer for solid terrain
//

#extension GL_ARB_gpu_shader5 : enable

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 gbufferData0;
layout(location = 1) out vec4 gbufferData1;
layout(location = 2) out vec4 gbufferData2;

in vec4 texlmcoord;
in vec3 color;
in vec3 viewPos;

noperspective in vec4 coordRange;
flat in int material;

#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/GbufferData.glsl"
#include "/libs/Common.glsl"
#include "/libs/Water.glsl"
#include "/libs/Parallax.glsl"
#include "/abza/materials/Ores.glsl"
#include "/abza/liquids/RainCover.glsl"
#include "/abza/materials/MaterialClass.glsl"
#include "/abza/materials/TerrainRules.glsl"
#include "/abza/materials/GbufferSurface.glsl"
#include "/abza/lighting/PlantSway.glsl"
#define ABZA_LIQUID_SURFACES
#include "/abza/liquids/Fluids.glsl"

#ifdef ABZA_PLANT_SWAY
    layout(location = 3) out vec4 entityCoordData;
    in vec2 abzaSway;
    flat in int abzaSwayKind;
#endif

#ifdef CAULDRON_WAVE
    #if WATER_TYPE == 0
        #define ABZA_CAULDRON_WAVES
    #endif
#endif

// Water in a cauldron, which is drawn opaque with the blocks
bool abzaCauldronWater() {
    #if MC_VERSION >= 260100
        return false;
    #else
        return material == 8192;
    #endif
}

// What the block is made of: by its PBR texture, its material class and its id; the glow of lamps and ores
void abzaTerrainMaterial(inout GbufferData data, vec2 texcoord) {
    if (abzaTerrainPlant(material)) {
        data.materialID = MAT_GRASS;
    }

    #ifdef MC_SPECULAR_MAP
        vec4 specularData = textureLod(specular, texcoord, 0.0);
        SPECULAR_FORMAT(data, specularData);
        abzaMaterialClass(data, material, specularData);
    #else
        abzaMaterialClass(data, material, vec4(0.0));
    #endif
    #if defined COMPANION_MIRROR && defined COMPANION_MATERIALS
        if (abzaIsMirror(data, material)) {
            data.materialID = MAT_MIRROR;
        }
    #endif

    #ifndef SPECULAR_EMISSIVE
        data.emissive = 0.0;
    #endif

    #ifdef HARDCODED_EMISSIVE
        float hardcodedEmissive = abzaHardcodedEmission(data.albedo.rgb, material);
        data.emissive += hardcodedEmissive * clamp(1.0 - data.emissive * 1e+3, 0.0, 1.0);
    #endif
    #ifdef GLOWING_ORES
        if (material >= ABZA_ORE_FIRST && material <= ABZA_ORE_LAST) {
            abzaOreGlow(data, color, material);
        }
    #endif
}

// What textures without a PBR map leave out: how smooth water in a cauldron is, the glow of lamps the pack doesn't know, how
// porous plants are
void abzaTerrainWithoutMap(inout GbufferData data) {
    data.smoothness += float(data.smoothness < 1e-3 && abzaCauldronWater());

    #ifdef MOD_LIGHT_DETECTION
        if (data.lightmap.x > 0.99999 && material < 0) {
            data.emissive += float(data.emissive < 1e-3 && data.materialID < 0.5);
        }
    #endif

    #ifndef LABPBR_POROSITY
        data.porosity = 0.0;
    #endif
    data.porosity += clamp(1.0 - data.porosity * 1e+3, 0.0, 1.0) * abzaTerrainPorosity(material);
}

#ifdef ABZA_CAULDRON_WAVES
    // Water in a cauldron: its material and its waves' normal, in the surface's axes
    vec3 abzaCauldronWaves(inout GbufferData data, vec3 mcPos, mat3 tbnMatrix, vec3 ripples, float wet) {
        data.albedo = vec4(color.rgb * 0.2, 1.0);
        data.smoothness = 1.0;
        data.metalness = 0.0;
        data.porosity = 0.0;
        data.emissive = 0.0;
        vec3 normal = waterWave(mcPos / 32.0, viewPos * tbnMatrix);
        normal.xy += ripples.xy * wet;
        return normal;
    }
#endif

#ifdef DIRECTIONAL_LIGHT_LEVEL
    // A light level (0 to 1) on a bumpy surface: more where the normal leans toward brighter ground, less on the other side.
    // change: the level's from pixel to pixel (x, y)
    float abzaDirectionalLevel(float level, vec2 change, vec3 normal, float strength) {
        vec3 dPosDX = dFdx(viewPos);
        vec3 dPosDY = dFdy(viewPos);
        vec3 toward = dPosDY * change.x - dPosDX * change.y;
        float towardLength = dot(toward, toward);
        if (towardLength > 0.0) {
            vec3 lightDir = cross(toward, cross(dPosDX, dPosDY)) / towardLength;
            level += dot(lightDir, normal) * strength * 15.0 / dot(lightDir, lightDir) * (level - level * level);
            level = clamp(level, 0.0, 1.0);
        }
        return level;
    }
#endif

void main() {
    vec2 dCoordDX = dFdx(texlmcoord.st);
    vec2 dCoordDY = dFdy(texlmcoord.st);
    vec2 textureScale;
    mat3 tbnMatrix = calcTbnMatrix(dCoordDX, dCoordDY, viewPos, textureScale);
    AbzaTexturePlace place = abzaTexturePlace(texlmcoord.st, dCoordDX, dCoordDY, textureScale, coordRange);

    float parallaxOffset = 0.0;
    vec3 parallaxSide = vec3(0.0, 0.0, 1.0);
    #ifdef PARALLAX
        #ifdef ABZA_CAULDRON_WAVES
            if (!abzaCauldronWater())
        #endif
        {
            parallaxOffset = abzaParallax(place, viewPos, tbnMatrix, parallaxSide);
        }
    #endif

    vec4 albedoData = abzaTextureColour(place);
    if (albedoData.w < alphaTestRef) discard;
    vec4 normalData = vec4(0.0);
    #ifdef MC_NORMAL_MAP
        normalData = abzaNormalTexel(place, albedoData);
    #endif
    albedoData.rgb *= color;

    GbufferData rawData = abzaBareSurface(albedoData, texlmcoord.pq, tbnMatrix[2], MAT_DEFAULT);
    rawData.parallaxOffset = parallaxOffset;
    abzaTerrainMaterial(rawData, place.at);

    vec3 worldPos = viewToWorldPos(viewPos);
    vec3 mcPos = worldPos + cameraPosition;
    bool isLiquid = material == 8195 || abzaLiquidSlotOf(material) > 0;
    vec4 liquidNormal = vec4(0.0, 0.0, 1.0, 0.0);
    if (isLiquid) {
        liquidNormal = abzaLiquidSurface(rawData, material, mcPos, mat3(gbufferModelViewInverse) * tbnMatrix, place.at);
    }
    abzaTerrainWithoutMap(rawData);

    float viewDepthInv = inversesqrt(dot(viewPos, viewPos));
    rawData.lightmap.y = abzaOpenSkyLight(rawData.lightmap.y, worldPos, mat3(gbufferModelViewInverse) * tbnMatrix[2]);
    float wetStrength = 0.0;
    if (!isLiquid && rawData.materialID != MAT_GRASS) {
        wetStrength = abzaRainOn(rawData, worldPos, true, abzaCauldronWater());
    }
    vec3 rippleNormal = wetStrength > 0.0 ? abzaRainRipples(mcPos, viewDepthInv) : vec3(0.0, 0.0, 1.0);

    #ifdef ABZA_RELIEF_NORMALS
        if (abzaOnRelief(rawData.parallaxOffset, parallaxSide)) {
            rawData.normal = abzaReliefNormal(place, tbnMatrix, parallaxSide, rippleNormal, wetStrength);
        } else
    #endif
    {
        vec3 normal;
        #ifdef ABZA_CAULDRON_WAVES
            if (abzaCauldronWater()) {
                normal = abzaCauldronWaves(rawData, mcPos, tbnMatrix, rippleNormal, wetStrength);
            } else
        #endif
        {
            normal = liquidNormal.w > 0.5 ? liquidNormal.xyz : abzaTextureNormal(place, normalData, rippleNormal, wetStrength);
        }
        rawData.normal = abzaTowardViewer(normalize(tbnMatrix * normal), tbnMatrix[2], viewPos * (-viewDepthInv));
    }

    #ifdef DIRECTIONAL_LIGHT_LEVEL
        vec2 dLightLevelDX = dFdx(rawData.lightmap);
        vec2 dLightLevelDY = dFdy(rawData.lightmap);
        rawData.lightmap.x = abzaDirectionalLevel(rawData.lightmap.x, vec2(dLightLevelDX.x, dLightLevelDY.x), rawData.normal, DIRECTIONAL_BLOCK_LIGHT_STRENGTH);
        rawData.lightmap.y = abzaDirectionalLevel(rawData.lightmap.y, vec2(dLightLevelDX.y, dLightLevelDY.y), rawData.normal, DIRECTIONAL_SKY_LIGHT_STRENGTH);
    #endif
    rawData.lightmap =
        clamp(rawData.lightmap + blueNoiseTemporal(gl_FragCoord.st * texelSize).xy * 2.0 / 255.0 - 1.0 / 255.0, 0.0, 1.0) *
        clamp(rawData.lightmap * 500.0, 0.0, 1.0);

    packUpGbufferDataSolid(rawData, gbufferData0, gbufferData1, gbufferData2);
    #ifdef ABZA_PLANT_SWAY
        entityCoordData = vec4(0.0, 0.0, 0.0, abzaPackSway(abzaSwayKind, abzaSway));
    #endif
}

#ifdef ABZA_PLANT_SWAY
/* RENDERTARGETS: 0,1,2,11 */
#else
/* DRAWBUFFERS:012 */
#endif

#define ABZA_NAN_PASS 1
#define ABZA_NAN_OUTPUTS abzaNanBad(gbufferData0) || abzaNanBad(gbufferData1) || abzaNanBad(gbufferData2)
#include "/abza/debug/NanDebugMain.glsl"
