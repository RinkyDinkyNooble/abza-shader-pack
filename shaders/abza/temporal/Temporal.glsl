//
//  ABZA Shader: temporal anti-aliasing history
//

// colortex13: frames of history behind each pixel (r, abzaTaaHistoryWeight), thin lights (gb, abza/temporal/ThinLights.glsl);
// written by Composite7

/*
const int colortex13Format = RGBA16F;
*/
const bool colortex13Clear = false;

uniform sampler2D colortex13;

// Thin lights are held in TAA_STYLE 2, unless the Super Resolution mod blends the frames: it takes colortex5 as the motion of
// what a pixel shows
#if TAA_STYLE == 2 && !SR_ENABLE
    #define ABZA_THIN_LIGHTS
#endif

// The longest history colortex13 counts, in frames
#define ABZA_TAA_FRAMES_MAX 99.0

// Largest depth buffer value of the held item and hand
#define ABZA_HAND_DEPTH_MAX (0.5 + 0.5 * MC_HAND_DEPTH + 1e-4)

// 0.0 where the history comes from held-item pixels of the previous frame but no held item is near the pixel now, 1.0 elsewhere
float abzaHandHistoryFactor(float closestDepth, float prevNearestDepth) {
    return 1.0 - float(closestDepth > ABZA_HAND_DEPTH_MAX && prevNearestDepth < ABZA_HAND_DEPTH_MAX);
}

// Depth at a texel as getClosestDepth reads it: the LOD depth added where no chunk is drawn
float abzaResolveDepth(ivec2 texel) {
    texel = clamp(texel, ivec2(0), ivec2(screenSize) - 1);
    float depth = texelFetch(depthtex0, texel, 0).r;
    #ifdef LOD
        depth += step(1.0, depth) * getLodDepthWater((vec2(texel) + 0.5) * texelSize);
    #endif
    return depth;
}

// 0.0 where a nearer surface lay within a pixel of the history's position (prevNearestDepth against prevDepth, this
// surface's depth in the previous frame) but none lies within two pixels of this one now: an edge that has moved off
// the pixel, whose colour the history still holds there. 1.0 elsewhere. The two-pixel reach keeps edges that only
// shift with the jitter.
float abzaUncoveredFactor(float closestDepth, float prevDepth, float prevNearestDepth) {
    if (prevNearestDepth + 1e-3 >= prevDepth) {
        return 1.0;
    }
    ivec2 texel = ivec2(gl_FragCoord.st);
    float nearest = closestDepth;
    for (int i = 0; i < 9; i++) {
        ivec2 offset = ivec2(i % 3, i / 3) * 2 - 2;
        if (i != 4) {
            nearest = min(nearest, abzaResolveDepth(texel + offset));
        }
    }
    return float(nearest + 1e-3 < abzaResolveDepth(texel));
}

// How far the surface at closest (getClosestDepth's depth) is from the camera, from 0.0 there to 1.0 far away (0.5 at
// 40 blocks) and for the sky
float abzaTaaDistanceFactor(vec3 closest) {
    vec3 viewPos;
    #ifdef LOD
        if (closest.z >= 2.0) {
            return 1.0;
        }
        if (closest.z > 1.0) {
            viewPos = projectionToViewPosLod(vec3(closest.st, closest.z - 1.0) * 2.0 - 1.0);
            return 1.0 - exp2(-0.025 * length(viewPos));
        }
    #endif
    if (closest.z >= 1.0) {
        return 1.0;
    }
    viewPos = projectionToViewPos(vec3(closest.st, closest.z) * 2.0 - 1.0);
    return 1.0 - exp2(-0.025 * length(viewPos));
}

// TAA_STYLE 0 and 2: the weight of a history that is accepted, less the faster the surface at depth crosses the screen
float abzaTaaMotionWeight(vec2 velocity, float depth) {
    return TAA_HISTORY_WEIGHT - TAA_HISTORY_WEIGHT * min(0.8, 4.5 * pow(dot(velocity, velocity), 0.25)) * step(depth, 0.999999);
}

#if TAA_STYLE == 2
    uniform sampler2D colortex11;

    // Whether the pixel shows an entity or a block entity (abza/materials/Entities.glsl)
    bool abzaShowsEntity(ivec2 texel) {
        return texelFetch(colortex11, texel, 0).z > 0.0;
    }
#endif

// TAA_STYLE 2: how far a surface crossed the screen beyond what the camera's turn alone explains, or its whole way where
// that is shorter (the hand). Not for entities, which can move along with the turn: their history is then not where velocity says
vec2 abzaMovementBeyondTurn(vec2 coord, vec2 velocity) {
    vec3 far = mat3(gbufferPreviousModelView) * (mat3(gbufferModelViewInverse) * projectionToViewPos(vec3(coord, 0.9) * 2.0 - 1.0));
    if (far.z > -1e-3) {
        return velocity;
    }
    vec2 beyond = velocity - (prevViewToProjectionPos(far).xy * 0.5 + 0.5 - coord);
    return dot(beyond, beyond) < dot(velocity, velocity) ? beyond : velocity;
}

#ifdef ABZA_THIN_LIGHTS
    #include "/abza/temporal/ThinLights.glsl"
#endif

// TAA's history weight, and in frames the history's length behind the pixel for colortex13. While the history is young
// every earlier frame counts the same. TAA_STYLE 0: then the weight given (accepted) applies. TAA_STYLE 1: then the
// weight stops 0.05 under TAA_HISTORY_WEIGHT far away and 0.3 under it close to the camera, where things cross the
// screen faster, and history sampled between pixel centres (in motion) counts up to a quarter less, which keeps moving
// surfaces sharp. As far as a thin light is held (hold; abza/temporal/ThinLights.glsl) its movement doesn't count, only how far
// off the pixel centres its history is sampled. accepted: 0.0 where the history is rejected.
float abzaTaaHistoryWeight(vec2 prevCoord, float accepted, float distanceFactor, float hold, out float frames) {
    frames = 0.0;
    // (not a number where the point lay in the previous camera's plane)
    if (!(accepted > 0.0)) {
        return 0.0;
    }
    vec2 prevTexel = prevCoord * screenSize;
    frames = min(texelFetch(colortex13, ivec2(prevTexel), 0).r + 1.0, ABZA_TAA_FRAMES_MAX);
    float young = frames / (frames + 1.0);
    vec2 centred = 1.0 - abs(2.0 * fract(prevTexel) - 1.0);
    float onCentre = sqrt(centred.x * centred.y);
    #if TAA_STYLE != 1
        #ifdef ABZA_THIN_LIGHTS
            accepted = mix(accepted, mix(min(ABZA_THIN_LIGHT_MOVING_WEIGHT, TAA_HISTORY_WEIGHT), TAA_HISTORY_WEIGHT, onCentre), hold);
        #endif
        return min(accepted, young);
    #else
        float weight = min(young, mix(TAA_HISTORY_WEIGHT - 0.3, TAA_HISTORY_WEIGHT - 0.05, distanceFactor));
        float offCentre = 0.75 + 0.25 * onCentre;
        frames *= offCentre;
        return weight * offCentre;
    #endif
}
