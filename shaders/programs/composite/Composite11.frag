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
//  Bloom stage 2: blur in x axis; Motion blur stage 2: small second blur
//

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 texBuffer3;
layout(location = 1) out vec4 texBuffer4;

in vec2 texcoord;

#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"

vec3 sampleBloomX(vec2 coord) {
    vec2 offset = uintBitsToFloat(floatBitsToUint(1.0 - coord) & 0x7F800000u);
    vec3 result = vec3(0.0);
    if (offset.x == offset.y) {
        ivec2 texel = ivec2(coord * screenSize);
        int maxTexelX = int(round(screenSize.x * (1.0 - offset.x))) - 1;
        int minTexelX = int(round(screenSize.x * (1.0 - 2.0 * offset.x)));

        const float weights[5] = float[5](0.27343750, 0.21875000, 0.10937500, 0.03125000, 0.00390625);
        vec3 totalColor = texelFetch(colortex4, texel, 0).rgb * weights[0];
        ivec2 sampleTexel0 = texel;
        ivec2 sampleTexel1 = texel;

        for (int i = 1; i < 5; i++) {
            sampleTexel0.x = min(maxTexelX, sampleTexel0.x + 1);
            sampleTexel1.x = max(minTexelX, sampleTexel1.x - 1);
            totalColor += (texelFetch(colortex4, sampleTexel0, 0).rgb + texelFetch(colortex4, sampleTexel1, 0).rgb) * weights[i];
        }
        result = totalColor;
    }
    return result;
}

vec3 smoothMotionBlur(vec2 coord) {
    vec3 totalColor = textureLod(colortex3, coord, 0.0).rgb;
    #ifdef MOTION_BLUR
        vec2 velocityCoord = coord;
        #if SR_ENABLE
            velocityCoord *= renderScale;
        #endif
        vec2 velocity = textureLod(colortex5, velocityCoord, 0.0).xy;
        #if SR_ENABLE
            velocity *= renderScale;
        #endif
        vec2 screenVelocity = velocity * screenSize;
        if (dot(screenVelocity, screenVelocity) > 1.0) {
            // Composite10's samples lie as far apart as five of these steps, moved by noise from pixel to pixel: five
            // points over that length even the noise out
            vec2 stepSize = velocity * (MOTION_BLUR_STRENGTH * 0.25 / (5.0 * MOTION_BLUR_QUALITY));
            for (int i = 1; i < 3; i++) {
                totalColor += textureLod(colortex3, coord + float(i) * stepSize, 0.0).rgb;
                totalColor += textureLod(colortex3, coord - float(i) * stepSize, 0.0).rgb;
            }
            totalColor *= 0.2;
        }
    #endif
    return totalColor;
}

void main() {
    texBuffer3 = vec4(smoothMotionBlur(texcoord), 1.0);
    texBuffer4 = vec4(sampleBloomX(texcoord), 1.0);
}

/* DRAWBUFFERS:34 */

#define ABZA_NAN_PASS 23
#define ABZA_NAN_OUTPUTS abzaNanBad(texBuffer3) || abzaNanBad(texBuffer4)
#include "/abza/debug/NanDebugMain.glsl"
