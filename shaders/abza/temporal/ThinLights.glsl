//
//  ABZA Shader: thin lights in TAA style 2 (Composite7; abza/temporal/Temporal.glsl)
//

// A light thinner than a pixel is in some of the frames of a jitter cycle and missing in the others. Where one was seen within
// the last cycle, its history is neither clipped to this frame's colours nor weighed less for motion. A pixel that misses the
// light now shows what lies behind it, which moves otherwise, so the history is followed by the light's own depth.
// Only what glows by itself counts, and neither entities nor the hand: reflections and mobs are treated as in style 0.
// colortex13: g 1.0 where a thin light is seen in this frame, then less each frame until nothing is left four frames after a
// cycle; b its distance along the view in blocks.

#define ABZA_THIN_LIGHT_FRAMES 20.0
// Frames after which the anti-aliasing's offsets start over (taaOffset in shaders.properties)
#define ABZA_JITTER_CYCLE 16.0
// The least a thin light glows, of 1.0
#define ABZA_THIN_LIGHT_GLOW 0.1
// A held light's history weight where it is sampled between pixel centres; on them it is TAA_HISTORY_WEIGHT
#define ABZA_THIN_LIGHT_MOVING_WEIGHT 0.8

struct AbzaThinLight {
    float kept;      // what is left at the pixel of a light seen in earlier frames, 0.0 to 1.0
    float distance;  // the light's distance along the view now, in blocks
    vec2 velocity;   // from the pixel to where the light's history is on screen
};

// How much the pixel glows by itself. Where nothing is drawn (the sky, far terrain) colortex1 holds an older frame: 0.0
float abzaPixelGlow(ivec2 texel) {
    texel = clamp(texel, ivec2(0), ivec2(screenSize) - 1);
    return texelFetch(depthtex0, texel, 0).r < 1.0 ? unpack2x8Bit(texelFetch(colortex1, texel, 0).w).y : 0.0;
}

// Whether the pixel shows a block, not an entity or the hand. depth: its depth buffer value
bool abzaThinLightPlace(ivec2 texel, float depth) {
    return depth > ABZA_HAND_DEPTH_MAX && !abzaShowsEntity(texel);
}

// Whether the pixel glows and along one of the four lines through it at most two pixels in a row do
bool abzaSeesThinLight(ivec2 texel) {
    float glow = abzaPixelGlow(texel);
    if (glow < ABZA_THIN_LIGHT_GLOW) {
        return false;
    }
    const ivec2 lines[4] = ivec2[4](ivec2(1, 0), ivec2(0, 1), ivec2(1, 1), ivec2(1, -1));
    for (int i = 0; i < 4; i++) {
        bool after = abzaPixelGlow(texel + lines[i]) < 0.5 * glow;
        bool before = abzaPixelGlow(texel - lines[i]) < 0.5 * glow;
        if (after && (before || abzaPixelGlow(texel - 2 * lines[i]) < 0.5 * glow) || before && abzaPixelGlow(texel + 2 * lines[i]) < 0.5 * glow) {
            return true;
        }
    }
    return false;
}

// Whether two distances in the same frame are of one light, a few pixels apart on it
bool abzaSameThinLight(float distance0, float distance1) {
    return abs(distance0 - distance1) < 0.03 * abs(distance1) + 0.1;
}

// What was left in the last frame at coord of the light at that distance. Another light that lies there doesn't count: taken
// over at this one's distance it would leave the other light's path, and be taken over anew each frame
float abzaThinLightLeft(vec2 coord, float distance) {
    vec2 place = coord * screenSize - 0.5;
    ivec2 corner = ivec2(floor(place));
    vec2 share = place - vec2(corner);
    float left = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 offset = ivec2(i & 1, i >> 1);
        vec2 state = texelFetch(colortex13, clamp(corner + offset, ivec2(0), ivec2(screenSize) - 1), 0).gb;
        vec2 weight = mix(1.0 - share, share, vec2(offset));
        left += state.x * weight.x * weight.y * float(abzaSameThinLight(state.y, distance));
    }
    return left;
}

// The light of the last frame that is at the pixel now, looked for around prevCoord, where the pixel's own surface was: the
// one with the most left there, and where that one isn't at the pixel, the next at another distance.
// depth: the surface's depth buffer value; seen: whether the surface is such a light itself, which then is the only one that
// counts
AbzaThinLight abzaKeptThinLight(vec2 coord, vec2 prevCoord, float depth, bool seen) {
    const ivec2 around[21] = ivec2[21](ivec2(0, 0), ivec2(-1, 0), ivec2(1, 0), ivec2(0, -1), ivec2(0, 1), ivec2(-1, -1), ivec2(1, -1), ivec2(-1, 1),
        ivec2(1, 1), ivec2(-2, 0), ivec2(2, 0), ivec2(0, -2), ivec2(0, 2), ivec2(-3, 0), ivec2(3, 0), ivec2(0, -3), ivec2(0, 3), ivec2(-4, 0),
        ivec2(4, 0), ivec2(0, -4), ivec2(0, 4));
    AbzaThinLight light = AbzaThinLight(0.0, 0.0, vec2(0.0));
    ivec2 lastTexel = ivec2(screenSize) - 1;
    ivec2 centre = ivec2(prevCoord * screenSize);
    float surface = depth < 1.0 ? screenToViewDepth(depth) : 1e6;
    float reach = 0.03 * surface + 0.1 + length(cameraMovement);
    float tried = -1e6;
    for (int attempt = 0; attempt < 2; attempt++) {
        vec2 found = vec2(0.0);
        ivec2 foundAt = ivec2(0);
        for (int i = 0; i < 21; i++) {
            ivec2 at = clamp(centre + around[i], ivec2(0), lastTexel);
            vec2 state = texelFetch(colortex13, at, 0).gb;
            if (state.x > found.x && !abzaSameThinLight(state.y, tried) && (!seen || abs(state.y - surface) < reach)) {
                found = state;
                foundAt = at;
            }
        }
        if (found.x <= 0.0) {
            return light;
        }
        tried = found.y;

        vec2 foundCoord = (vec2(foundAt) + 0.5) * texelSize;
        vec3 prevView = prevProjectionToViewPos(vec3(foundCoord, viewToScreenDepth(found.y)) * 2.0 - 1.0);
        vec3 view = worldToViewPos(prevViewToWorldPos(prevView) - cameraMovement);
        // (behind the camera, or something nearer has moved in front of it)
        if (view.z > -0.05 || surface < -view.z * 0.97 - 0.05) {
            continue;
        }
        vec2 velocity = foundCoord - (viewToProjectionPos(view).xy * 0.5 + 0.5);
        vec2 lightCoord = coord + velocity;
        if (any(greaterThanEqual(abs(lightCoord - 0.5), vec2(0.5)))) {
            continue;
        }
        float kept = abzaThinLightLeft(lightCoord, found.y) - 1.0 / ABZA_THIN_LIGHT_FRAMES;
        if (kept > 0.0) {
            return AbzaThinLight(kept, -view.z, velocity);
        }
    }
    return light;
}

// How far the history is held, from what is left of the light: wholly for a cycle
float abzaThinLightHold(float kept) {
    return clamp(kept * ABZA_THIN_LIGHT_FRAMES / (ABZA_THIN_LIGHT_FRAMES - ABZA_JITTER_CYCLE), 0.0, 1.0);
}

// The thin light at a pixel in this frame, for colortex13's g and b. prevCoord: where the pixel's surface was; depth: its depth
// buffer value; velocity and accepted (the history's weight): those of the light where one is held; hold: how far; seen: whether
// the pixel shows one
vec2 abzaThinLight(vec2 coord, ivec2 texel, vec2 prevCoord, float depth, inout vec2 velocity, inout float accepted, out float hold, out bool seen) {
    hold = 0.0;
    seen = false;
    if (!abzaThinLightPlace(texel, depth)) {
        return vec2(0.0);
    }
    seen = abzaSeesThinLight(texel);
    AbzaThinLight light = abzaKeptThinLight(coord, prevCoord, depth, seen);
    hold = abzaThinLightHold(light.kept);
    if (hold > 0.0) {
        velocity = light.velocity;
        accepted = abzaTaaMotionWeight(abzaMovementBeyondTurn(coord, velocity), 0.0);
    }
    return seen ? vec2(1.0, screenToViewDepth(depth)) : hold > 0.0 ? vec2(light.kept, light.distance) : vec2(0.0);
}

// A pixel that shows a thin light of which nothing was held starts its history anew
float abzaThinLightHistory(float frames, float hold, bool seen) {
    return seen ? min(frames, mix(2.0, ABZA_TAA_FRAMES_MAX, hold)) : frames;
}
