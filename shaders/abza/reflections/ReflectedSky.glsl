//
//  ABZA Shader: what a reflection ray that meets nothing shows: the sky, with its clouds, and where the sky doesn't reach the
//  light of what stands around (Composite0)
//

#ifndef ABZA_REFLECTED_SKY_GLSL
#define ABZA_REFLECTED_SKY_GLSL

#ifdef CLOUD_IN_REFLECTION
    #ifdef ABZA_CLOUD_SKY
        #include "/abza/sky/CloudSky.glsl"
    #endif
    #ifdef ABZA_REFLECTED_HALF_RES_CLOUDS
        #include "/abza/sky/ScreenClouds.glsl"
    #endif
#endif

#if defined SHADOW_AND_SKY && defined CLOUD_IN_REFLECTION
    // The clouds over the sky behind them (atmosphere: the air's light in it): Shaders Companion's where it draws them, else
    // the pack's, from the screen as far as it shows them
    vec3 abzaCloudsOver(vec3 sky, vec3 worldPos, vec3 worldDir, vec3 atmosphere, vec4 intersectionData) {
        #ifdef ABZA_CLOUD_SKY
        if (abzaCloudSkyOn()) {
            vec4 clouds = abzaCloudSkyClouds(worldPos, worldDir);
            sky = sky * (1.0 - clouds.a) + clouds.rgb;
        } else
        #endif
        {
            vec4 screenClouds = vec4(0.0);
            float onScreen = 0.0;
            #ifdef ABZA_REFLECTED_HALF_RES_CLOUDS
                onScreen = abzaScreenClouds(worldDir, screenClouds);
            #endif
            screenClouds.rgb += sky * (1.0 - screenClouds.a);
            if (onScreen < 1.0) {
                float cloudDepth;
                sky = sampleClouds(sky, atmosphere, worldPos, worldDir, shadowDirection, sunDirection, skyColorUp, intersectionData.xyz, 0.0, cloudDepth).rgb;
            }
            sky = mix(sky, screenClouds.rgb, onScreen);
        }
        return sky;
    }
#endif

// The sky in a direction from a point relative to the camera. sunShare: how much of the sun's own disc shows
vec3 abzaReflectedSky(vec3 worldPos, vec3 worldDir, float sunShare) {
    vec3 sky = vec3(0.0);
    #ifdef SHADOW_AND_SKY
        sky = abzaReflectedSun(worldDir) * sunShare;
        vec4 intersectionData = planetIntersectionData(worldPos, worldDir);
        vec3 atmosphere = vec3(0.0);
        #if ABZA_AIR == 1
            sky = singleAtmosphereScattering(sky, worldPos, worldDir, sunDirection, intersectionData, skyColorUp, 30.0, atmosphere);
        #endif
        #ifdef PLANE_CLOUD
            // Behind the other clouds from below them, before them from above
            vec4 planeCloud = planeClouds(worldPos, worldDir, sunDirection, skyColorUp, intersectionData.xyz);
            sky = mix(sky, planeCloud.rgb, planeCloud.a * float(worldPos.y + cameraPosition.y < PLANE_CLOUD_HEIGHT));
        #endif
        #ifdef CLOUD_IN_REFLECTION
            sky = abzaCloudsOver(sky, worldPos, worldDir, atmosphere, intersectionData);
        #endif
        #ifdef PLANE_CLOUD
            sky = mix(sky, planeCloud.rgb, planeCloud.a * float(worldPos.y + cameraPosition.y >= PLANE_CLOUD_HEIGHT));
        #endif
    #endif
    return sky;
}

#if defined SHADOW_AND_SKY && defined LIGHT_LEAKING_FIX
    // The sky light (0 to 1) of a ray in this direction: its start's, or all of it where the screen shows open sky that way
    float abzaSkyLightToward(vec3 worldDir, float skyLight) {
        vec3 viewDir = mat3(gbufferModelView) * worldDir;
        vec2 screenDir = viewDir.xy * vec2(gbufferProjection[0].x, gbufferProjection[1].y) / -viewDir.z;
        if (all(lessThan(abs(screenDir), vec2(1.0))) && viewDir.z < 0.0) {
            vec2 coord = screenDir * 0.5 + 0.5;
            #if SR_ENABLE
                coord *= renderScale;
            #endif
            float depth = textureLod(depthtex1, coord, 0.0).x;
            #ifdef LOD
                depth = min(depth, getLodDepthSolid(coord));
            #endif
            skyLight = clamp(skyLight + float(depth == 1.0), 0.0, 1.0);
        }
        return skyLight;
    }
#endif

#endif
