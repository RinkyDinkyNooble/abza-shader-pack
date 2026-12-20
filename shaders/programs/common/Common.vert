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
//  Common vertex shader for composite shader
//

out vec2 texcoord;

#ifdef AVERAGE_EXPOSURE
    out float prevExposure;
#endif

#define DOF_FOCUS_TEXTURE 2 // [0 1 2]

#ifdef SKY_COLOR_UP
    #include "/settings/CloudSettings.glsl"
#endif
#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/abza/temporal/KeptTexels.glsl"

#ifdef SKY_COLOR_UP
    out vec3 skyColorUp;
    #if (EXPOSURE_MODE == 1 || EXPOSURE_MODE == 2) && defined ABZA_SKY_COLOR_NOON
        out vec3 abzaSkyColorNoon;
    #endif

    #include "/libs/Atmosphere.glsl"
#endif

#ifdef PREV_HAND_ANIMATION
    out vec2 prevHandAnimation;
    out vec2 temporalHandRotation;

    #include "/libs/Common.glsl"
#endif

#ifdef HELD_LIGHT_SIDES
    #define ABZA_HELD_LIGHT_FIND
    #include "/abza/lighting/HeldLight.glsl"
#endif

#ifdef SMOOTH_CENTER_DEPTH
    out float smoothCenterDepth;

    #include "/libs/GbufferData.glsl"
#endif

void main() {
    vec2 offset = vec2(-float(gl_VertexID & 2), float(min(gl_VertexID, 1) << 1)) + vec2(1.0, -1.0);
    #if SR_ENABLE && !defined AFTER_SR && !defined ABZA_WHOLE_TARGET
        offset *= renderScale;
    #endif
    texcoord = offset;
    gl_Position = vec4(offset * 2.0 - 1.0, 0.0, 1.0);

    #ifdef AVERAGE_EXPOSURE
        prevExposure = texelFetch(colortex7, ABZA_KEPT_QUICK_BRIGHTNESS, 0).w;
    #endif

    #ifdef SMOOTH_CENTER_DEPTH
        float prevCenterDepth = texelFetch(colortex7, abzaKeptCorner(), 0).w;
        vec2 screenCenter = vec2(0.5);
        #if SR_ENABLE
            screenCenter *= renderScale;
        #endif
        #if DOF_FOCUS_TEXTURE == 0
            float currCenterDepth = textureLod(depthtex0, screenCenter, 0.0).x;
        #elif DOF_FOCUS_TEXTURE == 1
            float currCenterDepth = textureLod(depthtex1, screenCenter, 0.0).x;
        #else
            float currCenterDepth = textureLod(depthtex2, screenCenter, 0.0).x;
        #endif
        ivec2 centerTexel = ivec2(screenSize * screenCenter);
        vec4 centerGbufferData = texelFetch(colortex2, centerTexel, 0);
        float materialData = centerGbufferData.a;
        uint uMaterialData = floatBitsToUint(materialData * 65535.0 / 65536.0 + 65536.5 / 65536.0);
        #if (defined CORRECT_DOF_HAND_DEPTH) && (DOF_FOCUS_TEXTURE != 2)
            uint uMaterialID = (uMaterialData >> 20) & 0x0000007u;
            float handDepth = currCenterDepth / MC_HAND_DEPTH - 0.5 / MC_HAND_DEPTH + 0.5;
            if (uMaterialID == 2u && abs(handDepth - 0.5) < 0.5) {
                currCenterDepth = handDepth;
            }
        #endif
        #ifdef PARALLAX_DOF
            float viewCurrCenterDepth = screenToViewDepth(currCenterDepth);
            uint uParallaxOffset = ((uMaterialData << 3) & 0x007FFC00u) | 0x3F800000u;
            float parallaxOffset = uintBitsToFloat(uParallaxOffset) * 8192.0 / 8191.0 - 8192.0 / 8191.0;
            vec2 geoNormalData = centerGbufferData.xy * 2.0 - 1.0;
            float geoNormalZ = 1.0 - abs(geoNormalData.x) - abs(geoNormalData.y);
            viewCurrCenterDepth += (parallaxOffset * 0.2 * PARALLAX_DEPTH) / max(1e-5, abs(geoNormalZ));
            currCenterDepth = viewToScreenDepth(viewCurrCenterDepth);
        #endif
        // (no depth before the first frame)
        smoothCenterDepth = currCenterDepth;
        if (prevCenterDepth > 0.0 && prevCenterDepth <= 1.0) {
            smoothCenterDepth = mix(currCenterDepth, prevCenterDepth, exp(log(0.5) * frameTime * 10.0 / centerDepthHalflife));
        }
    #endif

    #ifdef SKY_COLOR_UP
        vec3 atmosphere;
        #if ABZA_AIR == 1
            skyColorUp = atmosphereScatteringUp(sunDirection.y, 30.0);
        #else
            skyColorUp = vec3(0.0);
        #endif
        #if (EXPOSURE_MODE == 1 || EXPOSURE_MODE == 2) && defined ABZA_SKY_COLOR_NOON
            #if ABZA_AIR == 1
                abzaSkyColorNoon = atmosphereScatteringUp(1.0, 30.0);
            #else
                abzaSkyColorNoon = vec3(0.0);
            #endif
        #endif
    #endif

    #if defined HELD_LIGHT_SIDES && defined ABZA_HELD_LIGHT
        abzaFindHeldLight();
    #endif

    #ifdef PREV_HAND_ANIMATION
        vec2 prevHandTurn = abzaKeptPair(ABZA_KEPT_HAND_TURN);
        float prevHandRotationX = prevHandTurn.x;
        float prevHandRotationY = prevHandTurn.y;
        float currHeadRotationX = atan(gbufferModelView[0].x, -gbufferModelView[2].x);
        float currHeadRotationY = asin(clamp(gbufferModelView[1].z, -1.0, 1.0));
        float blendFactor = exp2(-20.0 * frameTime);
        float currHandRotationX = mix(currHeadRotationX, prevHandRotationX + float(abs(currHeadRotationX - prevHandRotationX) > PI) * signMul(2.0 * PI, currHeadRotationX), blendFactor);
        float currHandRotationY = mix(currHeadRotationY, prevHandRotationY, blendFactor);
        temporalHandRotation = vec2(currHandRotationX, currHandRotationY);

        float prevHeadRotationX = atan(gbufferPreviousModelView[0].x, -gbufferPreviousModelView[2].x);
        float prevHeadRotationY = asin(clamp(gbufferPreviousModelView[1].z, -1.0, 1.0));
        prevHandRotationX = prevHeadRotationX - prevHandRotationX - float(abs(prevHeadRotationX - prevHandRotationX) > PI) * signMul(2.0 * PI, prevHeadRotationX);
        prevHandRotationY = prevHeadRotationY - prevHandRotationY;
        currHandRotationX = currHeadRotationX - currHandRotationX;
        currHandRotationY = currHeadRotationY - currHandRotationY;

        float prevHandAnimationX = (prevHandRotationX - currHandRotationX) * 0.1;
        float prevHandAnimationY = (prevHandRotationY - currHandRotationY) * 0.1;
        prevHandAnimation = vec2(prevHandAnimationX, prevHandAnimationY);
    #endif
}
