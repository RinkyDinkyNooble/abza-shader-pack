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
//  Gbuffer for stars and ignored sky overlay (skybasic)
//

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 gbufferData0;
layout(location = 1) out vec4 starData;

in vec3 color;
in float starVertex;
flat in vec3 starColor;

#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/abza/sky/Stars.glsl"

void main() {
    float star = abzaStarFragment(starVertex);
    vec3 skyColor = star > 0.5 ? abzaStarColor(starColor) : color;
    if (dot(skyColor, vec3(1.0)) < 1e-6) {
        discard;
    }
    gbufferData0 = vec4(skyColor, 1.0);
    starData = abzaStarData(skyColor, star);
}

/* DRAWBUFFERS:01 */

#define ABZA_NAN_PASS 0
#define ABZA_NAN_OUTPUTS abzaNanBad(gbufferData0) || abzaNanBad(starData)
#include "/abza/debug/NanDebugMain.glsl"
