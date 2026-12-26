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
//  Final sharpening
//

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 fragColor;

in vec2 texcoord;

#define FINAL_SHARPENING
// #define SHARPENING_DENOISE
#define SHARPENING_SRENGTH 0.5 // [0.0 0.05 0.1 0.15 0.2 0.25 0.3 0.35 0.4 0.45 0.5 0.55 0.6 0.65 0.7 0.75 0.8 0.85 0.9 0.95 1.0]
#define SHARPENING_LIMIT 0.18 // [0.0 0.02 0.04 0.06 0.08 0.1 0.12 0.14 0.16 0.18 0.2 0.22 0.24 0.26 0.28 0.3 0.32 0.34 0.36 0.38 0.4]

#include "/libs/Uniform.glsl"
#include "/abza/lattice/LatticeDebug.glsl"
#ifndef SETTINGS
    #include "/settings/GlobalSettings.glsl"
#endif
#ifdef LENS_DROPS
    #include "/abza/liquids/LensDrops.glsl"
#endif
#ifdef ABZA_HEAT
    #include "/libs/Common.glsl"
    #include "/libs/GbufferData.glsl"
    #include "/abza/sky/HeatShimmer.glsl"
#endif

// Copyright (C) 2025 Advanced Micro Devices, Inc.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files(the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and /or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions :
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

float luma2(vec3 color) {
    return dot(color, vec3(0.5, 1.0, 0.5));
}

float min3(float a, float b, float c) {
    return min(min(a, b), c);
}

float max3(float a, float b, float c) {
    return max(max(a, b), c);
}

// One channel's lobe from the ring's min and max. A ring all at 0 or all at 1 makes one limiter 0 / 0; that limiter is
// left out, as an IEEE max leaves out a NaN
float rcasLobe(float min4, float max4, float lowerLimiterMultiplier) {
    float hitMin = min4 / max(4.0 * max4, 1e-6) * lowerLimiterMultiplier;
    float hitMax = (1.0 - max4) / min(4.0 * min4 - 4.0, -1e-6);
    return max4 <= 0.0 ? hitMax : (min4 >= 1.0 ? -hitMin : max(-hitMin, hitMax));
}

vec3 FidelityFX_RCAS(sampler2D colortex, vec2 coord, vec3 colorE, vec2 pixelSize) {
    // Algorithm uses minimal 3x3 pixel neighborhood.
    //    b
    //  d e f
    //    h
    // Input and output might not be same size in Optifine, so we should use textureLod()
    vec3 colorB = textureLod(colortex, coord + vec2( 0.0, -1.0) * pixelSize, 0.0).rgb;
    vec3 colorD = textureLod(colortex, coord + vec2(-1.0,  0.0) * pixelSize, 0.0).rgb;
    vec3 colorF = textureLod(colortex, coord + vec2( 1.0,  0.0) * pixelSize, 0.0).rgb;
    vec3 colorH = textureLod(colortex, coord + vec2( 0.0,  1.0) * pixelSize, 0.0).rgb;
    // Luma times 2.
    float lumaB = luma2(colorB);
    float lumaD = luma2(colorD);
    float lumaE = luma2(colorE);
    float lumaF = luma2(colorF);
    float lumaH = luma2(colorH);
    // Noise detection.
    float nz = 0.25 * lumaB + 0.25 * lumaD + 0.25 * lumaF + 0.25 * lumaH - lumaE;
    float minLuma = min(min3(lumaB, lumaD, lumaF), lumaH);
    nz = clamp(abs(nz) / max(max3(max3(lumaB, lumaD, lumaE), lumaF, lumaH) - min(minLuma, lumaE), 1e-6), 0.0, 1.0);
    nz = float(-0.5) * nz + float(1.0);
    // Min and max of ring.
    float min4R = min(min3(colorB.r, colorD.r, colorF.r), colorH.r);
    float min4G = min(min3(colorB.g, colorD.g, colorF.g), colorH.g);
    float min4B = min(min3(colorB.b, colorD.b, colorF.b), colorH.b);
    float max4R = max(max3(colorB.r, colorD.r, colorF.r), colorH.r);
    float max4G = max(max3(colorB.g, colorD.g, colorF.g), colorH.g);
    float max4B = max(max3(colorB.b, colorD.b, colorF.b), colorH.b);
    // Limiters, these need to be high precision RCPs.
    float lowerLimiterMultiplier = clamp(lumaE / max(minLuma, 1e-6), 0.0, 1.0);
    float lobeR   = rcasLobe(min4R, max4R, lowerLimiterMultiplier);
    float lobeG   = rcasLobe(min4G, max4G, lowerLimiterMultiplier);
    float lobeB   = rcasLobe(min4B, max4B, lowerLimiterMultiplier);
    float lobe    = max(-SHARPENING_LIMIT, min(max3(lobeR, lobeG, lobeB), 0.0)) * SHARPENING_SRENGTH;
    // The result below divides by 4 * lobe + 1
    lobe = max(lobe, -0.24);
    // Apply noise removal.
    #ifdef SHARPENING_DENOISE
        lobe *= nz;
    #endif
    return (lobe * (colorB + colorD + colorF + colorH) + colorE) / (4.0 * lobe + 1.0);
}

void main() {
    #ifdef ABZA_HEAT
        vec2 seenAt = abzaHeatShimmer(texcoord);
    #else
        vec2 seenAt = texcoord;
    #endif
    vec3 color = textureLod(colortex0, seenAt, 0.0).rgb;
    #ifdef FINAL_SHARPENING
        vec2 pixelSize = 1.0 / vec2(textureSize(colortex0, 0));
        color = FidelityFX_RCAS(colortex0, seenAt, color, pixelSize);
    #endif
    #ifdef LENS_DROPS
        color = abzaLensDrops(color, texcoord);
    #endif
    #if LATTICE_DEBUG_VIEW > 0
        color = abzaLatticeDebug(color, texcoord);
    #endif
    fragColor = vec4(color, 1.0);
}

#define ABZA_NAN_PASS 27
#define ABZA_NAN_OUTPUTS abzaNanBad(fragColor)
#include "/abza/debug/NanDebugMain.glsl"
