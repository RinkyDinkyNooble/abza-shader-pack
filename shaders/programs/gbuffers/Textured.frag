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
//  Gbuffer for particles, entities and block entities
//

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 gbufferData0;
layout(location = 1) out vec4 gbufferData1;
layout(location = 2) out vec4 gbufferData2;
#if defined ENTITIES || defined END_PORTAL
    layout(location = 3) out vec4 entityCoordData;
#endif

in vec4 color;
in vec4 texlmcoord;
in vec3 viewPos;

noperspective in vec4 coordRange;

#ifdef ENTITIES
    flat in float abzaIsEntity;
#endif

#define ENTITY_TEXTURE_RESOLUTION 16 // [4 8 16 32 64 128 256 512 1024 2048 4096 8192]

#ifdef END_PORTAL
    uniform int blockEntityId;
#endif
#ifdef IRIS_INLINE_GLINT
    uniform float glintAlpha;
#endif

#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/GbufferData.glsl"
#include "/libs/Common.glsl"
#include "/libs/Parallax.glsl"
#include "/abza/materials/Entities.glsl"
#include "/abza/liquids/RainCover.glsl"
#include "/abza/materials/GbufferSurface.glsl"
#ifdef END_PORTAL
    // Block entities (gbuffers_block) take their block's material class: blockEntityId is the block state's id
    #include "/abza/materials/MaterialClass.glsl"
    #include "/abza/materials/BlockIds.glsl"
#endif
#if defined ENTITIES && defined FIX_HIT_FLASH
    // The game's overlay: white for a creeper or TNT about to explode, red for a hurt mob; a is how far it covers
    uniform vec4 entityColor;
#endif
#if defined HAND && defined COMPANION_HELD_ITEMS
    // Held items take their item's material class (abza/materials/HeldItems.glsl)
    #define ABZA_HELD_ITEM_CLASSES
    #include "/abza/materials/HeldItems.glsl"
#endif
#ifdef COMPANION_ENTITY_MATERIALS
    #if defined ENTITIES && !defined EMISSIVE
        // Entities, armour and items drawn in the world take their material classes (abza/materials/EntityMaterials.glsl)
        #define ABZA_ENTITY_CLASSES
        #include "/abza/materials/EntityMaterials.glsl"
    #endif
#endif

#ifdef ENTITY_VERTEX_TBN
    in mat3 vertexTbnMatrix;
#endif

#if defined PARTICLE && defined ENTITY_PARALLAX
    #undef ENTITY_PARALLAX
#endif

#ifdef END_PORTAL
    const vec3[] COLORS = vec3[](
        vec3(0.022087, 0.098399, 0.110818),
        vec3(0.011892, 0.095924, 0.089485),
        vec3(0.027636, 0.101689, 0.100326),
        vec3(0.046564, 0.109883, 0.114838),
        vec3(0.064901, 0.117696, 0.097189),
        vec3(0.063761, 0.086895, 0.123646),
        vec3(0.084817, 0.111994, 0.166380),
        vec3(0.097489, 0.154120, 0.091064),
        vec3(0.106152, 0.131144, 0.195191),
        vec3(0.097721, 0.110188, 0.187229),
        vec3(0.133516, 0.138278, 0.148582),
        vec3(0.070006, 0.243332, 0.235792),
        vec3(0.196766, 0.142899, 0.214696),
        vec3(0.047281, 0.315338, 0.321970),
        vec3(0.204675, 0.390010, 0.302066),
        vec3(0.080955, 0.314821, 0.661491)
    );

    mat2 mat2RotateZ(float radian) {
        return mat2(
            cos(radian), sin(radian),
            -sin(radian), cos(radian)
        );
    }

    vec2 endPortalLayer(vec2 coord, float layer) {
        vec2 offset = vec2(8.5 / layer, (1.0 + layer / 3.0) * (frameTimeCounter * 0.0015)) + 0.25;

        mat2 rotate = mat2RotateZ(radians(layer * layer * 8642.0 + layer * 18.0));

        return (4.5 - layer / 4.0) * (rotate * coord) + offset;
    }
#endif

vec2 calcTextureScale(vec2 dCoordDX, vec2 dCoordDY, vec3 position) {
    vec3 dPosDX = dFdx(position);
    vec3 dPosDY = dFdy(position);

    vec3 normal = cross(dPosDX, dPosDY);

    vec3 tangentHelper = dPosDY * dCoordDX.x - dPosDX * dCoordDY.x;
    vec3 tangent = cross(tangentHelper, normal);

    vec3 bitangentHelper = dPosDY * dCoordDX.y - dPosDX * dCoordDY.y;
    vec3 bitangent = cross(bitangentHelper, normal);

    float tangentLen = dot(tangent, tangent);
    tangentLen = inversesqrt(tangentLen + float(tangentLen == 0.0));
    float bitangentLen = dot(bitangent, bitangent);
    bitangentLen = inversesqrt(bitangentLen + float(bitangentLen == 0.0));

    vec2 textureScale = vec2(tangentLen * dot(tangentHelper, tangentHelper), bitangentLen * dot(bitangentHelper, bitangentHelper));

    return textureScale;
}

// The surface's axes in view space (tangent, bitangent, normal). textureScale: the texture coordinate's change per block
mat3 abzaEntityAxes(vec2 dCoordDX, vec2 dCoordDY, out vec2 textureScale) {
    #if !defined ENTITY_VERTEX_TBN || defined PARTICLE
        return calcTbnMatrix(dCoordDX, dCoordDY, viewPos.xyz, textureScale);
    #else
        textureScale = calcTextureScale(dCoordDX, dCoordDY, viewPos.xyz);
        // Gram-Schmidt process fron learnOpenGL
        vec3 T = vertexTbnMatrix[0];
        float TL = dot(T, T);
        T *= inversesqrt(TL + float(TL == 0.0));
        vec3 N = vertexTbnMatrix[2];
        float NL = dot(N, N);
        N *= inversesqrt(NL + float(NL == 0.0));
        // re-orthogonalize T with respect to N
        T = T - dot(T, N) * N;
        TL = dot(T, T);
        T *= inversesqrt(TL + float(TL == 0.0));
        // then retrieve perpendicular vector B with the cross product of T and N
        vec3 B = cross(T, N);

        return mat3(T, B * signI(dot(B, vertexTbnMatrix[1])), N);
    #endif
}

#ifdef END_PORTAL
    // An End portal or gateway: layers of stars seen through it
    void abzaEndPortal(inout GbufferData data, vec3 viewDir) {
        vec3 worldDir = -mat3(gbufferModelViewInverse) * viewDir;
        vec3 worldDirAbs = abs(worldDir);
        vec3 samplePartAbs = step(vec3(max(worldDirAbs.x, max(worldDirAbs.y, worldDirAbs.z))), worldDirAbs);
        vec3 samplePart = samplePartAbs * signI(worldDir);
        float intersection = 1.0 / dot(samplePartAbs, worldDirAbs);
        vec3 sampleOffsetRaw = samplePart - worldDir * intersection;
        vec2 sampleOffset = vec2(
            sampleOffsetRaw.x * (samplePartAbs.y + samplePart.z) - sampleOffsetRaw.z * samplePart.x,
            sampleOffsetRaw.y * (1.0 - samplePartAbs.y) + sampleOffsetRaw.z * samplePartAbs.y
        );
        vec2 endPortalCoord = vec2(0.5 + sampleOffset * 0.5);

        vec3 enderPortalColor = vec3(0.0);
        for (int i = 0; i < 15; i++) {
            enderPortalColor += texture(gtexture, endPortalLayer(endPortalCoord, i + 1.0)).rgb * COLORS[i];
        }

        data.albedo = vec4(clamp(enderPortalColor, vec3(0.0), vec3(1.0)), 1.0);
        data.metalness = 1.0;
        data.emissive = 1.0;
        data.materialID = MAT_END_PORTAL;
    }
#endif

// The vertices' colour, and whether the texture's goes over it: not on what is drawn without texture coordinates and partly
// see-through, which counts as opaque then. Leaves out what would only tint or shade what is behind it. noCoord: whether the
// texture coordinate stays the same from pixel to pixel
vec4 abzaVertexColour(bool noCoord, out bool textured) {
    vec4 vertexColour = color;
    textured = false;
    if (dot(abs(texlmcoord.st), vec2(1.0)) > 0.0) {
        #ifdef BEACON
            if (color.w < 0.999) discard;
        #endif
        #ifdef ENTITIES
            if (dot(color.rgb, vec3(1.0)) < 0.001 && abs(color.w - 0.5) < 0.49) discard;
        #endif
        #if defined ENTITIES || defined HAND
            if (entityId == ABZA_DECAL_ENTITY) discard;
        #endif
        textured = true;
    }
    #ifdef ENTITIES
        else {
            textured = abs(vertexColour.w - 0.5) > 0.499;
            vertexColour.w = clamp(vertexColour.w + float(!textured), 0.0, 1.0);
        }
    #endif
    #ifdef PARTICLE
        if (noCoord) {
            vertexColour = vec4(1.0);
        }
    #endif
    return vertexColour;
}

// What the surface is made of: by its PBR texture and the material class of the block, item or entity
void abzaTexturedMaterial(inout GbufferData data, vec2 texcoord) {
    vec4 specularData = vec4(0.0);
    #ifdef MC_SPECULAR_MAP
        specularData = texture(specular, texcoord);
        SPECULAR_FORMAT(data, specularData);
    #endif
    #ifdef END_PORTAL
        abzaMaterialClass(data, abzaListedId(blockEntityId), specularData);
    #endif
    #ifdef ABZA_HELD_ITEM_CLASSES
        abzaHeldItemClass(data, specularData);
    #endif
    #ifdef ABZA_ENTITY_CLASSES
        abzaEntityClass(data, specularData);
    #endif

    #if defined TRANSPARENT && !defined HAND
        data.smoothness += step(data.smoothness, 1e-3);
    #endif

    #ifndef SPECULAR_EMISSIVE
        data.emissive = 0.0;
    #endif

    #ifndef LABPBR_POROSITY
        data.porosity = 0.0;
    #endif

    #ifdef EMISSIVE
        data.emissive += step(data.emissive, 1e-3);
    #endif
    data.emissive = max(data.emissive, abzaETFEmissive(texlmcoord.p));
}

// A surface without texture coordinates (Physics Mod's snow, lines of entities) is plain, and glows where it has no texture
void abzaWithoutCoord(inout GbufferData data, bool textured) {
    data.parallaxOffset = 0.0;
    data.smoothness = 0.0;
    data.metalness = 0.0;
    data.porosity = 0.0;
    data.emissive = 0.0;
    #ifdef ENTITIES
        if (!textured) {
            data.albedo.rgb = vec3(1.0);
            data.emissive = 1.0;
        }
    #endif
}

void main() {
    vec2 dCoordDX = dFdx(texlmcoord.st);
    vec2 dCoordDY = dFdy(texlmcoord.st);
    vec2 textureScale;
    mat3 tbnMatrix = abzaEntityAxes(dCoordDX, dCoordDY, textureScale);
    float viewDepthInv = inversesqrt(dot(viewPos.xyz, viewPos.xyz));
    vec3 viewDir = viewPos.xyz * (-viewDepthInv);

    #if defined HAND
        const float materialID = MAT_HAND;
    #elif defined PARTICLE
        const float materialID = MAT_PARTICLE;
    #else
        const float materialID = MAT_DEFAULT;
    #endif
    GbufferData rawData = abzaBareSurface(vec4(0.0), texlmcoord.pq, tbnMatrix[2], materialID);

    #ifdef END_PORTAL
        if (blockEntityId == 8193) {
            abzaEndPortal(rawData, viewDir);
        } else
    #endif
    {
        bool noCoord = dot(abs(dCoordDX) + abs(dCoordDY), vec2(1.0)) < 1e-6;
        bool textured;
        vec4 albedoData = abzaVertexColour(noCoord, textured);
        AbzaTexturePlace place = abzaTexturePlace(texlmcoord.st, dCoordDX, dCoordDY, textureScale, coordRange);

        // Relief as deep as on a block with ENTITY_TEXTURE_RESOLUTION texels a side
        float parallaxScale = ENTITY_TEXTURE_RESOLUTION / max(place.scale.x * place.size.x, place.scale.y * place.size.y);
        place.scale *= max(parallaxScale, 0.0);
        vec3 parallaxSide = vec3(0.0, 0.0, 1.0);
        #ifdef ENTITY_PARALLAX
            #ifdef PARALLAX
                rawData.parallaxOffset = clamp(abzaParallax(place, viewPos.xyz, tbnMatrix, parallaxSide) * parallaxScale, 0.0, 1.0);
            #endif
        #endif

        vec4 texAlbedo = abzaTextureColour(place);
        vec4 normalData = vec4(0.0);
        #ifdef MC_NORMAL_MAP
            normalData = abzaNormalTexel(place, texAlbedo);
        #endif
        albedoData *= mix(vec4(1.0), texAlbedo, vec4(float(textured)));
        #ifdef COLORWHEEL
            float ao;
            vec4 overlayColor;
            clrwl_computeFragment(albedoData, albedoData, rawData.lightmap, ao, overlayColor);
            albedoData.rgb = mix(albedoData.rgb, overlayColor.rgb, overlayColor.a);
            rawData.lightmap = clamp(rawData.lightmap * 16.0 / 15.0 - 0.5 / 15.0, 0.0, 1.0);
        #endif
        if (albedoData.w < max(0.001, alphaTestRef)) discard;

        rawData.albedo = albedoData;
        abzaTexturedMaterial(rawData, place.at);
        #if defined ENTITIES && defined FIX_HIT_FLASH
            // Blended over the texture as the game does, after the material's rules, which go by the texture's own colour
            rawData.albedo.rgb = mix(rawData.albedo.rgb, entityColor.rgb, entityColor.a);
        #endif

        if (noCoord) {
            abzaWithoutCoord(rawData, textured);
        } else {
            #ifdef USE_RAIN_PUDDLE
                const bool puddles = true;
            #else
                const bool puddles = false;
            #endif
            vec3 worldPos = viewToWorldPos(viewPos.xyz);
            float wetStrength = abzaRainOn(rawData, worldPos, puddles, false);
            vec3 rippleNormal = wetStrength > 0.0 ? abzaRainRipples(worldPos + cameraPosition, viewDepthInv) : vec3(0.0, 0.0, 1.0);
            #if defined ABZA_RELIEF_NORMALS && defined ENTITY_PARALLAX
                if (abzaOnRelief(rawData.parallaxOffset, parallaxSide)) {
                    rawData.normal = abzaReliefNormal(place, tbnMatrix, parallaxSide, rippleNormal, wetStrength);
                } else
            #endif
            {
                vec3 normal = abzaTextureNormal(place, normalData, rippleNormal, wetStrength);
                rawData.normal = abzaTowardViewer(normalize(tbnMatrix * normal), tbnMatrix[2], viewDir);
            }
        }
        #ifdef IRIS_INLINE_GLINT
            if (mc_hasGlint()) {
                // The glint texture without the game's glint strength, as gbuffers_armor_glint draws it
                vec3 glint = mc_sampleGlint() / max(glintAlpha, 1e-3);
                rawData.albedo.rgb += glint * glint; // this is the specific blending glint uses
            }
        #endif
    }

    packUpGbufferDataSolid(rawData, gbufferData0, gbufferData1, gbufferData2);
    #ifdef ENTITIES
        entityCoordData = abzaEntityCoord(texlmcoord.st) * abzaIsEntity;
    #elif defined END_PORTAL
        // A block entity in front of an entity
        entityCoordData = vec4(0.0);
    #endif
}

/* DRAWBUFFERS:012 */

#if defined TRANSPARENT || defined PARTICLE
    #define ABZA_NAN_PASS 9
#else
    #define ABZA_NAN_PASS 1
#endif
#define ABZA_NAN_OUTPUTS abzaNanBad(gbufferData0) || abzaNanBad(gbufferData1) || abzaNanBad(gbufferData2)
#include "/abza/debug/NanDebugMain.glsl"
