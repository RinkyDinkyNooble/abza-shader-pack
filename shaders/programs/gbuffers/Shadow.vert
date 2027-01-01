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
//  Shadow
//

#extension GL_ARB_shader_storage_buffer_object : enable
#extension GL_ARB_shading_language_420pack : enable
#extension GL_ARB_shader_image_load_store : enable

#if MC_VERSION >= 11700
in vec4 mc_Entity;
in vec2 mc_midTexCoord;
#elif MC_VERSION >= 11500
layout(location = 11) in vec4 mc_Entity;
layout(location = 12) in vec4 mc_midTexCoord;
#else
layout(location = 10) in vec4 mc_Entity;
layout(location = 11) in vec4 mc_midTexCoord;
#endif

#ifdef PHYSICS_OCEAN_V2
    in float physics_waviness;
#endif

out vec4 color;
out vec3 worldNormal;
out vec2 texcoord;
out vec2 shadowOffset;
out float distortFixValue;
// 1 on the local player's model with what it wears and holds, 0 on everything else
flat out float abzaOwnModel;

#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/Common.glsl"
#include "/libs/PhysicsOcean.glsl"

uniform int renderStage;
uniform int entityId;
// entity.properties: minecraft:player
#define ABZA_PLAYER_ID 10000
#define ABZA_WSR_WRITE
#include "/abza/reflections/Voxels.glsl"
#include "/abza/reflections/PlayerModel.glsl"
#include "/abza/materials/BlockIds.glsl"

#if defined IS_IRIS && !defined COLORWHEEL
    // Text in the air (name tags, their background, the icons beside them) casts no shadow. Iris makes several programs of
    // this file: in those for text and for entities it puts an int from the vertices in place of currentRenderedItemId, and
    // in those for entities, armour and items it gives main a vec4 overlayColor. The types of the two names tell them apart
    #define ABZA_TEXT_TEST
    const float currentRenderedItemId = 0.0;
    const bool overlayColor = false;

    bool abzaIsText(int itemId, bool overlay) {
        return true;
    }

    bool abzaIsText(int itemId, vec4 overlay) {
        return false;
    }

    bool abzaIsText(float itemId, bool overlay) {
        return false;
    }
#endif

const int shadowMapResolution = 2048; // [64 128 256 512 1024 2048 4096 8192 16384]
const float realShadowMapResolution = shadowMapResolution * MC_SHADOW_QUALITY;
#ifdef ABZA_LAMPS_SUN
    // The mod draws a beam into the corner of a large shadow map: a quarter has no more texels than the beam's own map
    const float abzaBeamResolution = min(realShadowMapResolution, 2048.0);
#endif

#ifdef ABZA_LAMPS_SUN
    // 1 while the map of a flashlight's beam is drawn, 0 in the sun's
    flat out float abzaBeam;

    // Shaders Companion draws the beams of flashlights in the sun's shadow step, with a perspective (its API.md, "Lamps"). The
    // projection alone tells them apart: shadowModelView and all other uniforms hold the sun's throughout
    #define ABZA_BEAM_PASS (gl_ProjectionMatrix[2][3] < -0.5)
    // What isn't a block casts no shadow from nearer to the lamp than this (blocks): its holder's hand, the gun beside it. The mod
    // turns the clip distance on for them
    #define ABZA_BEAM_NEAR 0.8
#else
    #define ABZA_BEAM_PASS false
#endif

void main() {
    #ifdef ABZA_LAMPS_SUN
        abzaBeam = float(ABZA_BEAM_PASS);
        gl_ClipDistance[0] = 1.0;
    #endif
    float blockId = abzaListedId(mc_Entity.x);
    #ifdef ABZA_WSR
        if (!ABZA_BEAM_PASS) {
            abzaVoxelize(gl_Vertex.xyz, (gl_TextureMatrix[0] * gl_MultiTexCoord0).st, mc_midTexCoord.st, int(blockId));
        }
    #endif
    #ifdef ABZA_WSR_PLAYER
        if (!ABZA_BEAM_PASS) {
            abzaCapturePlayer(gl_Vertex.xyz, (gl_TextureMatrix[0] * gl_MultiTexCoord0).st);
        }
    #endif
    #if defined SHADOW_AND_SKY || defined END_FLASH || defined ABZA_LAMPS_SUN
        color = gl_Color;
        worldNormal = normalize(mat3(shadowModelViewInverse) * gl_NormalMatrix * gl_Normal);
        texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).st;
        #ifdef PHYSICS_OCEAN_V3
            vec4 vertexPos = vec4(physics_oceanVertex(gl_Vertex.xyz), 1.0);
            vec4 viewPos = gl_ModelViewMatrix * vertexPos;
        #elif defined PHYSICS_OCEAN
            #ifdef PHYSICS_OCEAN_V2
                // transform gl_Vertex (since it is the raw mesh, i.e. not transformed yet)
                float baseWaveHeight = physics_waveHeight(gl_Vertex.xz, PHYSICS_ITERATIONS_OFFSET, physics_waviness, physics_gameTime);
                float rippleHeight = physics_rippleVertexHeight(gl_Vertex.xz);
                // pass this to the fragment shader to fetch the texture there for per fragment normals
                vec3 physics_localPosition = vec3(gl_Vertex.x, gl_Vertex.y + baseWaveHeight + rippleHeight, gl_Vertex.z);
            #else
                float physics_localWaviness = texelFetch(physics_waviness, ivec2(gl_Vertex.xz) - physics_textureOffset, 0).r;
                vec3 physics_localPosition = gl_Vertex.xyz + vec3(0.0, physics_waveHeight(gl_Vertex.xz, PHYSICS_ITERATIONS_OFFSET, physics_localWaviness, physics_gameTime), 0.0);
            #endif

            vec4 viewPos = gl_ModelViewMatrix * vec4(physics_localPosition, 1.0);
        #else
            vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
        #endif
        vec3 worldPos = mat3(shadowModelViewInverse) * viewPos.xyz + shadowModelViewInverse[3].xyz;
        distortFixValue = dot(worldPos, worldNormal);
        abzaOwnModel = float(entityId == ABZA_PLAYER_ID && dot(worldPos, worldPos) < 6.25);
        #ifdef ABZA_LAMPS_SUN
            if (ABZA_BEAM_PASS) {
                // Blocks come relative to the camera. The camera's place as the lamp sees it is in the projection's last column
                worldPos = gl_Vertex.xyz;
                vec3 fromCamera = viewPos.xyz - gl_ProjectionMatrix[3].xyw;
                abzaOwnModel = float(entityId == ABZA_PLAYER_ID && dot(fromCamera, fromCamera) < 6.25);
            }
        #endif

        #ifdef PLANT_WAVE
            int material = int(blockId);
            if (material == 8198) {
                material = 16896;
            }
            if (abs(blockId - 8206.5) < 1.0) {
                material = int(abs(max(abs(gl_Normal.x), abs(gl_Normal.z)) - 0.5) < 0.4) * (18432 + (material - 8206) * 1024);
            }
            if (material == 8209) {
                material = 16896;
                if (abs(max(abs(gl_Normal.x), abs(gl_Normal.z)) - 0.5) < 0.4) {
                    material = 18944 + 1024 * int(mc_midTexCoord.t < gl_MultiTexCoord0.t);
                }
            }
            if (material == 8210) {
                material = 18944;
            }

            vec3 mcPos = worldPos + cameraPosition;
            int commonWave = max(0, material) & 0x4E00;
            if (commonWave > 16384) {
                int waveType = commonWave & 0x0600;
                vec2 waveNoise = vec2(
                    smooth3DNoise((mcPos / vec3(6.0, 4.0, 12.0) + vec3(1.0,-0.2, 0.5) * frameTimeCounter * PLANT_WAVE_SPEED) / 64.0) - 0.4,
                    smooth3DNoise((mcPos / vec3(2.0, 1.0, 1.0 ) + vec3(1.0, 0.4,-2.0) * frameTimeCounter * PLANT_WAVE_SPEED) / 64.0) - 0.5
                ) * (PLANT_WAVE_STRENGTH + weatherStrength * PLANT_WAVE_RAIN_EXTRA_STRENGTH);
                if ((commonWave & 0x0200) == 0) {
                    float height = float(((commonWave & 0x0400) >> 10) + int(mc_midTexCoord.t > gl_MultiTexCoord0.t));
                    worldPos.xz -= (waveNoise.x * vec2(0.1, 0.05) + waveNoise.y * vec2(0.02, 0.02)) * height;
                }
                else if ((commonWave & 0x0600) == 0x0200) {
                    vec3 waveOffset = waveNoise.x * vec3(0.1 , 0.04, 0.07) + waveNoise.y * vec3(0.02, 0.01, 0.02);
                    waveOffset *= clamp(1.0 - abs(gl_Normal) * float(blockId == 8210), 0.0, 1.0);
                    worldPos -= waveOffset;
                }
            }
            #ifdef ABZA_LAMPS_SUN
                if (ABZA_BEAM_PASS) {
                    if (commonWave > 16384) {
                        viewPos.xyz = (gl_ModelViewMatrix * vec4(worldPos, 1.0)).xyz;
                    }
                }
                else
            #endif
            viewPos.xyz = mat3(shadowModelView) * worldPos + shadowModelView[3].xyz;
        #endif

        shadowOffset = vec2(0.0, 0.0);
        bool isWater = blockId == 8192 || (blockId == 8194 && gl_Color.b - gl_Color.r > 0.1);
        if (isWater) {
            color.rgb = worldPos;
            float lightDotNormal = dot(shadowModelViewInverse[2].xyz, worldNormal);
            #ifdef ABZA_LAMPS_SUN
                if (ABZA_BEAM_PASS) {
                    lightDotNormal = dot(normalize(viewPos.xyz), normalize(gl_NormalMatrix * gl_Normal));
                }
            #endif
            color.a = 0.98 - pow(1.0 - clamp(abs(lightDotNormal), 0.0, 1.0), 5.0) * 0.98;
        }
        float isWaterF = float(isWater);
        shadowOffset.y = -isWaterF;
        float isTransparent = float(abs(textureLod(gtexture, mc_midTexCoord.st + 1e-6, 0.0).w - 0.5) + 1e-4 < 0.49) * (1.0 - isWaterF);
        shadowOffset.x = -isTransparent;
        #if defined ABZA_LAMPS_SUN && defined ABZA_LAMPS_GROUND && !defined COLORWHEEL
            // In a beam's map plants have the fourth quarter, left and below (none are among what Colorwheel draws)
            if (ABZA_BEAM_PASS && abzaGroundPlant(int(mc_Entity.x), gl_Normal)) {
                shadowOffset = vec2(-1.0);
            }
        #endif

        #ifdef ABZA_LAMPS_SUN
            if (ABZA_BEAM_PASS) {
                // As the sun's, in the same quarters, but without the distortion: a beam's texels are finest near the lamp anyway
                gl_Position = vec4(
                    gl_ProjectionMatrix[0][0] * viewPos.x, gl_ProjectionMatrix[1][1] * viewPos.y, gl_ProjectionMatrix[2][2] * viewPos.z + gl_ProjectionMatrix[3][2], -viewPos.z
                );
                gl_Position.xy = gl_Position.xy * 0.5 + (0.5 + shadowOffset) * gl_Position.w;
                gl_Position.z += 1e+6 * clamp(abs(texcoord.y - 0.5) - 2.0, 0.0, 1.0);
                gl_ClipDistance[0] = gl_Position.w - ABZA_BEAM_NEAR;
                shadowOffset *= 0.5 * abzaBeamResolution;
                #ifdef ABZA_TEXT_TEST
                    if (abzaIsText(currentRenderedItemId, overlayColor)) {
                        gl_Position = vec4(1.1, 1.1, 1.1, 1.0);
                    }
                #endif
                return;
            }
        #endif
        #if !(defined SHADOW_AND_SKY || defined END_FLASH)
            // No sun
            gl_Position = vec4(1.1, 1.1, 1.1, 1.0);
            return;
        #endif
        gl_Position = gl_ProjectionMatrix * viewPos;
        float clipLengthInv = inversesqrt(max(dot(gl_Position.xy, gl_Position.xy), 1e-20));
        float shadowDistortion = log2(distortionStrength / clipLengthInv + 1.0) / log2(distortionStrength + 1.0) * 0.5;
        gl_Position.xy *= max(0.0, clipLengthInv * shadowDistortion);
        gl_Position.xy = gl_Position.xy + 0.5 + shadowOffset;
        gl_Position.z *= 0.2;
        gl_Position.z += 1e+6 * clamp(abs(texcoord.y - 0.5) - 2.0, 0.0, 1.0);

        shadowOffset *= 0.5 * realShadowMapResolution;
    #else
        color = vec4(1.0);
        worldNormal = vec3(0.0);
        texcoord = vec2(0.0);
        shadowOffset = vec2(0.0);
        abzaOwnModel = 0.0;
        gl_Position = vec4(1.1, 1.1, 1.1, 1.0);
    #endif
    #if defined ABZA_WSR_PLAYER && ABZA_DIRECT_LIGHT == 0
        gl_Position = vec4(1.1, 1.1, 1.1, 1.0);
    #endif
    #ifdef ABZA_TEXT_TEST
        if (abzaIsText(currentRenderedItemId, overlayColor)) {
            gl_Position = vec4(1.1, 1.1, 1.1, 1.0);
        }
    #endif
}
