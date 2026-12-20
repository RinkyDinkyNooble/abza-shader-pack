//
//  ABZA Shader: the rules of a history, what is kept of a picture from one frame to the next: the half-resolution clouds
//  (abza/sky/HalfClouds.glsl) and volumetric light (abza/sky/VolumetricResolve.comp), rough reflections
//  (abza/reflections/ReflectionAccumulation.glsl); the anti-aliasing (Composite7) and the clouds for reflections
//  (abza/sky/CloudSkyPass.comp) take the jump from here. A history
//  - is read where its point was on screen in the last frame (abzaHistoryPlace, or abzaHistoryView and abzaHistoryScreen),
//  - is dropped after a jump (abzaHistoryJumped),
//  - leaves out texels that another frame wrote (abzaFrameTag; not needed where every texel is written every frame) and ones
//    that hold no number (abzaHistorySound),
//  - is held to what this frame found around it as far as the camera's movement shifts it (AbzaHistoryBox).
//  Needs libs/GbufferData.glsl.
//

#ifndef ABZA_HISTORY_GLSL
#define ABZA_HISTORY_GLSL

// Whether the camera jumped since the last frame, over 32 blocks (a teleport): what was kept shows another place
bool abzaHistoryJumped() {
    return dot(cameraMovement, cameraMovement) > 1024.0;
}

// A point relative to the camera in the last frame's view (z 0 or more: behind that camera), and such a point's screen coordinate
vec3 abzaHistoryView(vec3 worldPos) {
    return prevWorldToViewPos(worldPos + cameraMovement);
}

vec2 abzaHistoryScreen(vec3 prevView) {
    return prevViewToProjectionPos(prevView).xy * 0.5 + 0.5;
}

// The screen coordinate in the last frame of a point relative to the camera that has itself moved by so much since. False
// after a jump, and where that point was behind the camera or off the screen. slide: how far, in texels of a size-sized
// screen, the camera's own movement and the point's shifted it, without the camera's turn
bool abzaHistoryPlace(vec3 worldPos, vec3 moved, vec2 size, out vec2 coord, out float slide) {
    coord = vec2(0.0);
    slide = 0.0;
    vec3 prevView = abzaHistoryView(worldPos - moved);
    if (abzaHistoryJumped() || prevView.z > -1e-3) {
        return false;
    }
    coord = abzaHistoryScreen(prevView);
    if (any(greaterThanEqual(abs(coord - 0.5), vec2(0.5)))) {
        return false;
    }
    vec3 unmoved = prevWorldToViewPos(worldPos);
    slide = unmoved.z > -1e-3 ? 1e3 : length((coord - 0.5 - prevViewToProjectionPos(unmoved).xy * 0.5) * size);
    return true;
}

// The mark of the frame a texel was written in. count, a power of two: after how many frames the marks start over, as many as
// the texel has room for
float abzaFrameTag(int frame, int count) {
    return float(frame & (count - 1));
}

// Whether a texel of the history can be used: NaN or infinity in it would stay there for good and spread
bool abzaHistorySound(vec4 value) {
    return all(notEqual(floatBitsToUint(value) & uvec4(0x7F800000u), uvec4(0x7F800000u)));
}

// What this frame alone holds around a texel: the smallest and largest of its neighbours' values
struct AbzaHistoryBox {
    vec4 low;
    vec4 high;
};

AbzaHistoryBox abzaHistoryBoxStart() {
    return AbzaHistoryBox(vec4(1e30), vec4(-1e30));
}

void abzaHistoryBoxAdd(inout AbzaHistoryBox box, vec4 value) {
    box.low = min(box.low, value);
    box.high = max(box.high, value);
}

// How much of the history's check applies at a slide: none where the camera's movement shifted the picture by less than a
// tenth of a texel, all of it from a texel on
float abzaHistoryHold(float slide) {
    return smoothstep(0.1, 1.0, slide);
}

// History held to the box, and how far it can be trusted (trust, 0 to 1: 0 where it lay outside the box by as much as the
// box is wide)
vec4 abzaHistoryBoxHold(AbzaHistoryBox box, vec4 history, float slide, out float trust) {
    float hold = abzaHistoryHold(slide);
    vec4 held = clamp(history, box.low, box.high);
    vec4 off = abs(history - held) / max(box.high - box.low, 0.02 * max(abs(box.high), vec4(1e-3)));
    trust = 1.0 - hold * clamp(max(max(off.x, off.y), max(off.z, off.w)), 0.0, 1.0);
    return mix(history, held, hold);
}

#endif
