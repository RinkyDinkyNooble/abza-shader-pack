//
//  ABZA Shader: realistic clouds at half resolution (deferred13, scale 0.5): this frame's march (deferred13_a,
//  abza/sky/CloudMarch.comp) blended with the previous frames'
//

#extension GL_ARB_gpu_shader5 : enable

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 cloudLight;
layout(location = 1) out vec4 cloudInfo;

#define ABZA_CLOUD_PASS

#include "/settings/CloudSettings.glsl"
#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/Common.glsl"
#include "/libs/Atmosphere.glsl"
#include "/libs/Cloud.glsl"
#include "/libs/GbufferData.glsl"
#include "/abza/sky/HalfClouds.glsl"

/*
const int colortex8Format = RGBA16F;
const int colortex9Format = RGBA16F;
*/
const bool colortex8Clear = false;
const bool colortex9Clear = false;

void main() {
    cloudLight = vec4(0.0);
    cloudInfo = vec4(-1.0, -1.0, ABZA_CLOUD_DEPTH_MAX, 0.0);
    #ifdef ABZA_HALF_RES_CLOUDS
        ivec2 texel = ivec2(gl_FragCoord.xy);
        vec2 coord = gl_FragCoord.xy * 2.0 * texelSize;
        cloudLight = texelFetch(abzaCloudRawTex, texel, 0);
        cloudInfo = texelFetch(abzaCloudRawInfoTex, texel, 0);
        float state = cloudInfo.a;

        // This frame's march in the 3 x 3 texels around: the range of the clouds' light and cover and of their distances,
        // and, for a texel that wasn't marched, the mean of those next to it
        AbzaHistoryBox box = abzaHistoryBoxStart();
        vec2 nearest = vec2(ABZA_CLOUD_DEPTH_MAX);
        vec2 farthest = vec2(-1.0);
        vec4 nextLight = vec4(0.0);
        vec2 nextDepths = vec2(0.0);
        float nextCover = 0.0;
        float nextCount = 0.0;
        if (state != ABZA_CLOUD_HIDDEN) {
            ivec2 lastTexel = ivec2(screenSize * 0.5) - 1;
            for (int i = 0; i < 9; i++) {
                ivec2 offset = ivec2(i % 3, i / 3) - 1;
                ivec2 around = clamp(texel + offset, ivec2(0), lastTexel);
                vec4 info = texelFetch(abzaCloudRawInfoTex, around, 0);
                if (info.a != ABZA_CLOUD_MARCHED) {
                    continue;
                }
                vec4 light = texelFetch(abzaCloudRawTex, around, 0);
                abzaHistoryBoxAdd(box, light);
                if (info.r > 0.0) {
                    nearest = min(nearest, info.rg);
                    farthest = max(farthest, info.rg);
                }
                if (offset.x == 0 || offset.y == 0) {
                    nextLight += light;
                    nextDepths += max(info.rg, vec2(0.0)) * light.a;
                    nextCover += light.a * float(info.r > 0.0);
                    nextCount += 1.0;
                }
            }
        }
        bool around = farthest.x > 0.0;

        // The distance to reproject at: the texel's clouds', else the nearest around it, else those the texel had last frame,
        // else where the ray enters the layer (from inside it, some way off)
        float rayLength = cloudInfo.r > 0.0 ? cloudInfo.r : (around ? nearest.x : texelFetch(colortex9, texel, 0).r);
        bool hit = true;
        if (rayLength <= 0.0) {
            vec3 worldDir = normalize(mat3(gbufferModelViewInverse) * screenToViewPos(coord, 1.0));
            rayLength = abzaCloudStart(worldDir, planetIntersectionData(gbufferModelViewInverse[3].xyz, worldDir).z, hit);
            rayLength = rayLength > 1.0 ? rayLength : 1000.0;
        }
        vec4 history;
        vec2 depths;
        float slide;
        float weight = hit ? abzaCloudHistory(coord, rayLength, cloudInfo.b, history, depths, slide) : 0.0;
        if (state == ABZA_CLOUD_HIDDEN) {
            // The clouds behind keep their history (reprojected, unchanged) while hidden, so where the surface moves away (a
            // mob, the camera passing a post) they come back converged instead of starting over. It counts a little less each
            // frame, so clouds hidden for long, which have drifted since, give way to new ones.
            cloudInfo.a = 0.0;
            if (weight > 0.0) {
                cloudLight = history;
                cloudInfo = vec4(depths, cloudInfo.b, 0.99 * min(weight, 1.0));
            }
            cloudInfo.a = abzaCloudTag(frameCounter, cloudInfo.a);
            return;
        }
        float trust = 1.0;
        if (weight > 0.0 && nextCount > 0.0) {
            slide *= around ? max(rayLength / nearest.y, 1.0) : 1.0;
            history = abzaHistoryBoxHold(box, history, slide, trust);
            if (depths.x > 0.0 && around) {
                depths = mix(depths, clamp(depths, nearest, farthest), abzaHistoryHold(slide));
            }
        }
        if (state == ABZA_CLOUD_CARRIED) {
            // Not marched this frame: the history, or the texels next to it where there is none
            if (weight > 0.0) {
                cloudLight = history;
                cloudInfo = vec4(depths, cloudInfo.b, 0.99 * min(weight, 1.0));
            } else {
                cloudLight = nextLight / max(nextCount, 1.0);
                cloudInfo = vec4(nextCover > 1e-4 ? nextDepths / nextCover : vec2(-1.0), cloudInfo.b, nextCount > 0.0 ? 0.5 : 0.0);
            }
            cloudInfo.a = abzaCloudTag(frameCounter, cloudInfo.a);
            return;
        }
        // (What one march alone weighs)
        cloudInfo.a = 0.5;
        if (weight > 0.0) {
            float keep = abzaCloudHistoryWeight;
            #ifdef ABZA_COMPANION_CLOUDS
                if (abzaCompanionClouds() && abzaCCCarries()) {
                    keep = ABZA_CC_HISTORY_WEIGHT;
                }
            #endif
            // Clouds that pass close to the camera do so at different speeds within one texel: less of their history
            keep *= 1.0 - 0.6 * clamp(10.0 * length(cameraMovement - abzaCloudsMoved()) / rayLength, 0.0, 1.0);
            // A texel that came on screen a few frames ago has the plain average of its frames until then, so its first
            // march doesn't linger
            keep = min(weight, keep) * trust;
            cloudInfo.a = 1.0 / (2.0 - keep);
            // The distances by how much cloud each side holds, so a side without clouds leaves them alone
            float newShare = (1.0 - keep) * cloudLight.a * float(cloudInfo.r > 0.0);
            float oldShare = keep * history.a * float(depths.x > 0.0);
            float share = newShare + oldShare;
            cloudInfo.rg = share > 1e-4 ? (cloudInfo.rg * newShare + depths * oldShare) / share : vec2(-1.0);
            cloudLight = mix(cloudLight, history, keep);
        }
        cloudInfo.a = abzaCloudTag(frameCounter, cloudInfo.a);
    #endif
}

/* DRAWBUFFERS:89 */

#define ABZA_NAN_PASS 6
#define ABZA_NAN_SCALE 2
#define ABZA_NAN_OUTPUTS abzaNanBad(cloudLight) || abzaNanBad(cloudInfo)
#include "/abza/debug/NanDebugMain.glsl"
