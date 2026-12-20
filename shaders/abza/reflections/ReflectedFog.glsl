//
//  ABZA Shader: the fog before what a reflection shows (Composite0). Needs skyColorUp,
//  abza/sky/AirFog.glsl, abza/liquids/LiquidFog.glsl and in the End libs/Galaxy.glsl
//

#ifndef ABZA_REFLECTED_FOG_GLSL
#define ABZA_REFLECTED_FOG_GLSL

// How much of the sun's own disc a surface of this smoothness mirrors: none up to 0.9, all of it from 0.95
float abzaSunDiscShare(float smoothness) {
    return clamp(smoothness * 20.0 - 18.0, 0.0, 1.0);
}

// What a reflection ray brings. light: its light; blocks: the distance travelled; toSky: whether it met nothing; skyLight (0
// to 1): the sky light along it; indoor: the light of what stands around that the ray can't see, which no fog lies before
struct AbzaReflected {
    vec3 light;
    float blocks;
    bool toSky;
    float skyLight;
    vec3 indoor;
};

// The fog along a ray from worldPos (relative to the camera) through what the camera is in, over what it brings; in the End
// the stars behind it too. noise: 0 to 1
vec3 abzaReflectedFog(AbzaReflected seen, vec3 worldPos, vec3 worldDir, float smoothness, float noise) {
    vec3 light = seen.light;
    int medium = abzaEyeMedium();
    if (medium != ABZA_MEDIUM_AIR) {
        return abzaMediumFog(light, medium, worldDir, seen.blocks, skyColorUp, seen.skyLight, abzaWeatherAt(worldPos));
    }
    #ifdef THE_END
        light = endFogTotal(light, seen.blocks);
        if (seen.toSky) {
            light += endStars(worldDir) * exp2(50.0 * (smoothness - 1.0));
        }
        #ifdef END_FLASH
            light +=
                SUNLIGHT_BRIGHTNESS * endFlashIntensity * PI * vec3(0.5, 0.2, 0.8) * miePhase(dot(worldDir, shadowDirection), 0.6, 0.36) *
                (1.0 - exp(-seen.blocks * (blindnessFactor + 0.003))) * 0.003 / (blindnessFactor + 0.003);
            light += endFlashDisc(worldDir, shadowDirection, vec3(300.0)) * float(seen.toSky) * abzaSunDiscShare(smoothness);
        #endif
    #elif defined NETHER
        light = netherFogTotal(light, seen.blocks);
    #else
        light = abzaAirFog(
            light,
            AbzaAirStretch(worldPos, worldDir, seen.blocks, seen.toSky, seen.skyLight, smoothstep(0.0, 0.7, seen.skyLight), vec2(0.0)),
            noise
        );
    #endif
    return light;
}

#endif
