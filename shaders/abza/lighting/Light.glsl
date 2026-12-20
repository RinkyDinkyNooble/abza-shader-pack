//
//  ABZA Shader: per-world light
//

// Time-of-day and rain darkening the game applies to the fog colour, and the biome's rainfall eased over a few seconds (shaders.properties)
uniform vec3 abzaFogDivisor;
uniform float abzaHumidity;

// Change to the realistic cloud amount in the current biome
#define ABZA_CLOUD_EXTRA (ABZA_CLOUD_AMOUNT + ABZA_CLOUD_HUMIDITY * (abzaHumidity - 0.5))

// Direct light from the sun by day and the moon by night (the night light, or with STAR_TINTED_MOONLIGHT the world's
// ABZA_STAR_MOONLIGHT). With air, the atmosphere colours it (Sundial's sunlightColor); without, it stays white and only
// the horizon cuts it off.
vec3 abzaSunColor() {
    float day = clamp(sunDirection.y * 1e+5, 0.0, 1.0);
    #if ABZA_AIR == 1
        vec3 light = sunlightColor;
    #else
        vec3 light = vec3(clamp(shadowDirection.y * 30.0, 0.0, 1.0));
    #endif
    #ifdef STAR_TINTED_MOONLIGHT
        vec3 moonLight = ABZA_STAR_MOONLIGHT;
    #else
        vec3 moonLight = ABZA_NIGHT_LIGHT;
    #endif
    return light * mix(moonLight * nightBrightness, ABZA_DAY_LIGHT, day);
}

// Sundial's curve from a light level (0 to 1) to light: fade 0.75 for sky light, VANILLA_BLOCK_LIGHT_FADE for block light
float abzaLightCurve(float level, float fade) {
    float light = 1.0 / (fade - fade * fade / (1.0 + fade) * level) - 1.0 / fade;
    return light * light;
}

// The light level (0 to 1) a light source in the player's hand gives blocks from it
float abzaHeldLevel(float blocks) {
    return heldBlockLightValue / 15.0 * clamp(1.0 - blocks / 15.0, 0.0, 1.0);
}

// Block light of this light level (0 to 1) at a point relative to the camera, raised by a light source in the player's
// hand. heldTilt: how far a normal map turns the surface toward that source (above 0) or away from it; it counts by the
// share of the light that is the source's. All block light in the world comes from here: on terrain and entities, water,
// glass and particles, and on what reflections find
vec3 abzaBlockLight(float level, vec3 worldPos, float heldTilt) {
    #ifdef IS_IRIS
        float held = abzaHeldLevel(length(worldPos + relativeEyePosition));
        heldTilt *= clamp(1.0 - level / max(held, 1e-5), 0.0, 1.0);
        level = max(level, held);
        level = clamp(level + heldTilt * (level - level * level), 0.0, 1.0);
    #endif
    return abzaLightCurve(level, VANILLA_BLOCK_LIGHT_FADE) * commonLightColor;
}

vec3 abzaBlockLight(float level, vec3 worldPos) {
    return abzaBlockLight(level, worldPos, 0.0);
}

#ifdef CLOUD_TYPE
    // The sky's light on terrain before its light-level curve: the sky's colour (skyColor) and a share of the
    // direct light (sunShare of sunLight: the world's ABZA_AMBIENT times SHADE_FILL on surfaces, 1 in the air), less in
    // weather; times abzaSkyFillWeather, the rain's dimming of all of it. In programs with settings/CloudSettings.glsl.
    vec3 abzaSkyFill(vec3 skyColor, vec3 sunLight, float sunShare, float weather) {
        return skyColor * 0.8 + sunLight * 2.0 * sunShare * SUNLIGHT_BRIGHTNESS * (1.0 - (0.75 + 0.25 * float(CLOUD_TYPE != 2)) * weather);
    }

    float abzaSkyFillWeather(float weather) {
        return 1.0 - 0.75 * (1.0 - exp2(-RF_DENSITY * 4.0)) * weather;
    }
#endif

// Exposure multiplier for the time of day; with exposure off, the day value (worlds with a fixed time keep theirs)
float abzaExposureScale() {
    #if EXPOSURE_MODE == 2 && ABZA_FIXED_TIME == 0 && defined ABZA_WORLD
        return ABZA_DAY_EXPOSURE;
    #else
        return mix(ABZA_NIGHT_EXPOSURE, ABZA_DAY_EXPOSURE, smoothstep(-0.1, 0.1, sunDirection.y));
    #endif
}

// Linear fog colour of the current biome, scaled so its brightest channel is 1
vec3 abzaFogAlbedo() {
    vec3 color = max(fogColor / max(abzaFogDivisor, vec3(0.02)), vec3(1e-6));
    color /= max(color.r, max(color.g, color.b));
    return pow(color, vec3(2.2));
}

// Colour of the volumetric fog
vec3 abzaMistTint() {
    #if ABZA_MIST_TINT == 1
        return abzaFogAlbedo();
    #else
        return vec3(1.0);
    #endif
}
