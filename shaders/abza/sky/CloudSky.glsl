//
//  ABZA Shader: Shaders Companion's clouds in every direction, for reflections of the sky: deferred12_a
//  (abza/sky/CloudSkyPass.comp) marches them into one image, a part of it each frame, Composite0 reads it
//
//  The image holds two sets of pictures, each picture taken from one point. Still water shows the camera the clouds as they
//  look from the camera's mirror image in it, so the low set has the upper half of the sky from the camera's mirror image in the
//  sea. While the camera is up from the sea, the own set has every direction from the camera, for the surfaces up there with it.
//  Of a set's three pictures one is marched while the last two marched are shown, the newer one fading in over the older. The
//  points they were taken from are kept relative to the camera and move with the clouds' wind, so a ray from anywhere reads the
//  picture where it would meet the clouds.
//
//  Beside the pictures' state its buffer holds the clouds' shadow, worked out every frame on a grid around where the light to
//  the land about the camera crosses them: what reflections find off screen is shaded by the same clouds as the screen, though
//  Composite0 has no texture units for the mod's.
//

#ifndef ABZA_CLOUD_SKY_GLSL
#define ABZA_CLOUD_SKY_GLSL

// Texels per side of a picture, and the frames one is marched in
#define ABZA_CLOUD_SKY_SIDE 1024
#define ABZA_CLOUD_SKY_FRAMES 16
// Texels per side of a picture marched in one frame: the first one after joining a world or a jump, and in fast flight
// among the clouds
#define ABZA_CLOUD_SKY_FIRST 256
#define ABZA_CLOUD_SKY_MAGIC 4247.0
// The sets
#define ABZA_CLOUD_SKY_LOW 0
#define ABZA_CLOUD_SKY_OWN 1
// Points per side of the shadow's grid, the blocks between them (a power of two: the points stay where they are in the world
// while the camera moves) and the points at its edge over which the shadow fades out
#define ABZA_CLOUD_SHADE_SIDE 128
#define ABZA_CLOUD_SHADE_STEP 32.0
#define ABZA_CLOUD_SHADE_FADE 8.0
#if defined CLOUD_SHADOW && defined FIX_REFLECTED_CLOUD_SHADOW
    #define ABZA_CLOUD_SHADE
#endif

// turn: the picture being marched (0 to 2), the part of it marched in that frame (-1 in the frame that starts over), how much
// the set counts (0 to 1; 0: not kept), with it
// pictures: the point each was taken from, relative to the camera (xyz), and its texels per side (w), 0 for none
struct AbzaCloudSkySet {
    vec4 turn;
    vec4 pictures[3];
};

// The state after a frame, in turn by frame parity.
// head: the magic, the frame, the mod's wind offset (zw)
// heights: over the camera, the clouds' base and their lower part (xy) and the sea (z, below 0)
// shade: the shadow's grid, relative to the camera: its height (x) and its first point (yz); the planet's curve (w)
struct AbzaCloudSkyState {
    vec4 head;
    vec4 heights;
    vec4 shade;
    AbzaCloudSkySet sets[2];
};

#ifdef ABZA_CLOUD_SKY_PASS
    layout(std430, binding = 3) buffer abzaCloudSkyBuffer {
#else
    layout(std430, binding = 3) readonly buffer abzaCloudSkyBuffer {
#endif
    AbzaCloudSkyState abzaCloudSkyStates[2];
    // The share of the light let through at each point of the grid
    float abzaCloudShade[ABZA_CLOUD_SHADE_SIDE * ABZA_CLOUD_SHADE_SIDE];
};

vec2 abzaSignNotZero(vec2 v) {
    return vec2(v.x < 0.0 ? -1.0 : 1.0, v.y < 0.0 ? -1.0 : 1.0);
}

// Octahedral maps of the directions (y up) onto 0 to 1: of all of them, or of the upper half alone
vec2 abzaCloudSkyCoord(vec3 dir, bool upper) {
    dir /= abs(dir.x) + abs(dir.y) + abs(dir.z);
    if (upper) {
        return vec2(dir.x + dir.z, dir.x - dir.z) * 0.5 + 0.5;
    }
    vec2 p = dir.y < 0.0 ? (1.0 - abs(dir.zx)) * abzaSignNotZero(dir.xz) : dir.xz;
    return p * 0.5 + 0.5;
}

vec3 abzaCloudSkyDir(vec2 coord, bool upper) {
    vec2 p = coord * 2.0 - 1.0;
    if (upper) {
        p = vec2(p.x + p.y, p.x - p.y) * 0.5;
        return normalize(vec3(p.x, 1.0 - abs(p.x) - abs(p.y), p.y));
    }
    float y = 1.0 - abs(p.x) - abs(p.y);
    if (y < 0.0) {
        p = (1.0 - abs(p.yx)) * abzaSignNotZero(p);
    }
    return normalize(vec3(p.x, y, p.y));
}

#ifdef ABZA_CLOUD_SKY_PASS
    layout(rgba16f) uniform image2D abzaCloudSky;
#else
    layout(rgba16f) uniform readonly image2D abzaCloudSky;
#endif

// Where a set's picture starts in the image, which holds them one under another
ivec2 abzaCloudSkyCorner(int set, int picture) {
    return ivec2(0, (set * 3 + picture) * ABZA_CLOUD_SKY_SIDE);
}

// One picture's clouds in a direction from a point (relative to the camera): light and cover, bilinear. taken: its entry in
// the set's pictures; heights: the state's
vec4 abzaCloudSkyPicture(int set, int picture, vec4 taken, vec4 heights, vec3 pos, vec3 worldDir) {
    bool upper = set == ABZA_CLOUD_SKY_LOW;
    int side = int(taken.w);
    // The direction from where it was taken to about where the ray meets the clouds, smooth over the sky: their lower part, or
    // clouds some way off for a point among them
    float away = clamp((abs(heights.y - pos.y) + 64.0) / (abs(worldDir.y) + 0.05), mix(64.0, 600.0, smoothstep(heights.x, heights.y, pos.y)), 4000.0);
    vec3 dir = normalize(worldDir + (pos - taken.xyz) / away);
    if (upper && dir.y <= 0.0) {
        return vec4(0.0);
    }
    vec2 at = abzaCloudSkyCoord(dir, upper) * float(side) - 0.5;
    ivec2 corner = ivec2(floor(at));
    vec2 blend = at - vec2(corner);
    vec4 clouds = vec4(0.0);
    for (int i = 0; i < 4; i++) {
        ivec2 offset = ivec2(i & 1, i >> 1);
        ivec2 texel = corner + offset;
        if (!upper) {
            // Over an edge of the map of all directions it goes on beside itself, mirrored
            if (texel.x < 0 || texel.x >= side) {
                texel = ivec2(clamp(texel.x, 0, side - 1), side - 1 - texel.y);
            }
            if (texel.y < 0 || texel.y >= side) {
                texel = ivec2(side - 1 - texel.x, clamp(texel.y, 0, side - 1));
            }
        }
        texel = clamp(texel, ivec2(0), ivec2(side - 1));
        clouds += imageLoad(abzaCloudSky, texel + abzaCloudSkyCorner(set, picture)) * abzaCornerWeight(blend, offset);
    }
    return clouds;
}

#ifndef ABZA_CLOUD_SKY_PASS
    // Whether this frame has pictures of the clouds (the mod draws them in this dimension)
    bool abzaCloudSkyOn() {
        vec4 head = abzaCloudSkyStates[frameCounter & 1].head;
        return head.x == ABZA_CLOUD_SKY_MAGIC && int(head.y) == frameCounter;
    }

    #ifdef ABZA_CLOUD_SHADE
        // Light let through the clouds to a point (relative to the camera) from the light in shadowDirection, as
        // abzaCompanionCloudShadow has it; all of it past the grid
        float abzaCloudSkyShadow(vec3 pos) {
            vec4 shade = abzaCloudSkyStates[frameCounter & 1].shade;
            float below = shade.x - pos.y - dot(pos.xz, pos.xz) * shade.w;
            if (below <= 0.0 || shadowDirection.y <= 0.02) {
                return 1.0;
            }
            vec2 at = (pos.xz + shadowDirection.xz * (below / shadowDirection.y) - shade.yz) / ABZA_CLOUD_SHADE_STEP;
            vec2 toEdge = min(at, float(ABZA_CLOUD_SHADE_SIDE - 1) - at);
            float within = min(toEdge.x, toEdge.y);
            if (within <= 0.0) {
                return 1.0;
            }
            ivec2 corner = ivec2(at);
            vec2 blend = at - vec2(corner);
            float light = 0.0;
            for (int i = 0; i < 4; i++) {
                ivec2 offset = ivec2(i & 1, i >> 1);
                ivec2 point = corner + offset;
                light += abzaCloudShade[point.y * ABZA_CLOUD_SHADE_SIDE + point.x] * abzaCornerWeight(blend, offset);
            }
            return mix(1.0, light, min(within / ABZA_CLOUD_SHADE_FADE, 1.0));
        }
    #endif

    // The clouds of one set, its last two pictures blended
    vec4 abzaCloudSkyOf(int set, AbzaCloudSkySet kept, vec4 heights, vec3 pos, vec3 worldDir) {
        int newer = (int(kept.turn.x) + 2) % 3;
        int older = (newer + 2) % 3;
        vec4 clouds = abzaCloudSkyPicture(set, newer, kept.pictures[newer], heights, pos, worldDir);
        float share = (kept.turn.y + 1.0) / float(ABZA_CLOUD_SKY_FRAMES);
        if (share < 1.0 && kept.pictures[older].w > 0.0) {
            clouds = mix(abzaCloudSkyPicture(set, older, kept.pictures[older], heights, pos, worldDir), clouds, share);
        }
        return clouds;
    }

    // The clouds a ray from a point (relative to the camera) meets: their light and how much they cover what is behind
    vec4 abzaCloudSkyClouds(vec3 pos, vec3 worldDir) {
        AbzaCloudSkyState state = abzaCloudSkyStates[frameCounter & 1];
        // A surface takes the set whose point is closer to the camera's mirror image in itself, both sets around halfway from
        // the sea to the camera; one among the clouds the own set
        vec4 heights = state.heights;
        float own = max(1.0 - smoothstep(0.25, 0.75, pos.y / heights.z), smoothstep(heights.x, heights.y, pos.y)) * state.sets[ABZA_CLOUD_SKY_OWN].turn.z;
        vec4 clouds = vec4(0.0);
        if (own < 1.0) {
            clouds = abzaCloudSkyOf(ABZA_CLOUD_SKY_LOW, state.sets[ABZA_CLOUD_SKY_LOW], heights, pos, worldDir);
        }
        if (own > 0.0) {
            clouds = mix(clouds, abzaCloudSkyOf(ABZA_CLOUD_SKY_OWN, state.sets[ABZA_CLOUD_SKY_OWN], heights, pos, worldDir), own);
        }
        return clouds;
    }
#endif

#endif
