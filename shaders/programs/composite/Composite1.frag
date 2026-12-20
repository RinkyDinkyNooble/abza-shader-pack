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
//  Reflection filter stage 1
//

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 texBuffer0;
layout(location = 1) out vec4 texBuffer4;

// abzaRA as a texture: the rays and what was kept with them (abza/reflections/ReflectionHistoryPass.comp)
uniform sampler2D abzaRATex;

in vec2 texcoord;

#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/Common.glsl"
#include "/libs/GbufferData.glsl"
#include "/abza/reflections/ReflectionPlaces.glsl"
#include "/abza/reflections/ReflectionRate.glsl"

vec4 abzaKeptRay(ivec2 texel) {
    return texelFetch(abzaRATex, abzaRAWritten(texel), 0);
}

#define ABZA_FILTER_FROM(texel) abzaKeptRay(texel)
#include "/libs/ReflectionFilter.glsl"
#define ABZA_HAND_RAYS
#include "/abza/reflections/HandReflections.glsl"

void main() {
    ivec2 texel = ivec2(gl_FragCoord.xy);
    vec4 reflectionColor = abzaKeptRay(texel);
    if (abzaHandMarked(reflectionColor.w)) {
        reflectionColor = abzaHandRays(texel, reflectionColor);
    } else {
        #if ROUGH_REFLECTION_RATE > 1
            // A pixel whose tracer answered for it this frame (Composite0) and that has kept nothing takes its reflection, then the filter
            if (reflectionColor.w == ABZA_REFLECTION_SHARED) {
                reflectionColor = abzaKeptRay(abzaReflectionTracer(texel));
            }
        #endif
        float depth = getWaterDepth(texcoord);
        #ifdef LOD
            depth += float(depth == 1.0) * (getLodDepthWater(texcoord) - 1.0);
        #endif
        if (abs(depth) < 1.0 && reflectionColor.w > 1e-6) {
            #ifndef COMPANION_DEBUG_VIEW
                // (Not with "Reflection paths (debug)": blurring its colours together would make up paths)
                reflectionColor = reflectionFilter(reflectionColor, texel, 6.0, false);
            #endif
        }
        // (below 0: the hand's)
        reflectionColor.w = max(reflectionColor.w, 0.0);
    }
    // (what the weather left in colortex4, for Composite3)
    texBuffer0 = vec4(vec3(0.0), texelFetch(colortex4, texel, 0).w);
    texBuffer4 = reflectionColor;
}

/* DRAWBUFFERS:04 */

#define ABZA_NAN_PASS 12
#define ABZA_NAN_OUTPUTS abzaNanBad(texBuffer0) || abzaNanBad(texBuffer4)
#include "/abza/debug/NanDebugMain.glsl"
