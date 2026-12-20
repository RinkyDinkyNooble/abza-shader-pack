//
//  ABZA Shader: the ambient light on a surface, on screen (Deferred12) and off it (the mod's views, abza/reflections/)
//

#ifndef ABZA_AMBIENT_GLSL
#define ABZA_AMBIENT_GLSL
    #ifdef BASIC_LIGHT
        #define ABZA_BASIC_LIGHT BASIC_LIGHT
    #elif defined SHADOW_AND_SKY
        #define ABZA_BASIC_LIGHT 3e-4
    #else
        #define ABZA_BASIC_LIGHT 0.01
    #endif

    // A rough surface's weight for ambient light (abzaAmbientWeight's, abza/lighting/Material.glsl)
    const float ABZA_ROUGH_AMBIENT = 1.0 + 1.0 / PI;

    // The minimum light, night vision (nightLight), block light (abzaBlockLight, with its heldTilt) and sky light weighted
    // by the normal's direction (plants count as facing up), before ambient occlusion, bounce light and the surface's own
    // weight. worldPos is relative to the camera. sides: the share taken of block light and of sky light by a surface that
    // knows their sides (abza/lighting/HeldLight.glsl), 1 on others
    vec3 abzaAmbientLight(float blockLevel, float skyLevel, vec3 worldPos, vec3 normal, bool plant, vec3 nightLight, float heldTilt, vec2 sides) {
        vec3 light = ABZA_BASIC_LIGHT + nightLight;
        light += abzaBlockLight(blockLevel, worldPos, heldTilt) * sides.x;
        #if defined SHADOW_AND_SKY && ABZA_SKYLIGHT == 1
            vec3 skyNormal = plant ? vec3(0.0, 1.0, 0.0) : normal;
            float skyLightStrength = abzaLightCurve(skyLevel, 0.75) *
                (skyNormal.y * 0.3 + 0.6 + mix(dot(skyNormal, sunDirection), dot(skyNormal, shadowDirection), clamp(-sunDirection.y * 10.0, 0.0, 1.0)) * 0.2);
            float weather = abzaWeatherAt(worldPos);
            light += skyLightStrength * sides.y * abzaSkyFill(skyColorUp, sunColor, ABZA_AMBIENT * SHADE_FILL, weather) * abzaSkyFillWeather(weather);
        #endif
        return light;
    }

    vec3 abzaAmbientLight(float blockLevel, float skyLevel, vec3 worldPos, vec3 normal, bool plant, vec3 nightLight) {
        return abzaAmbientLight(blockLevel, skyLevel, worldPos, normal, plant, nightLight, 0.0, vec2(1.0));
    }
#endif
