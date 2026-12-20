//
//  ABZA Shader: planet fog
//

#ifndef ABZA_FOG_GLSL
#define ABZA_FOG_GLSL

// The fog's density is constant up to the base height and falls off exponentially above it.
// Integral of that density profile from the base height to height y (negative below the base).
#define ABZA_FOG_FALLOFF_SCALED (ABZA_FOG_FALLOFF * PLANET_FOG_HEIGHT)

float abzaFogHeightIntegral(float y) {
    float above = y - ABZA_FOG_BASE;
    return above < 0.0 ? above : ABZA_FOG_FALLOFF_SCALED * (1.0 - exp(-above / ABZA_FOG_FALLOFF_SCALED));
}

// Length of a ray weighted by the density profile: start height, vertical direction, length in blocks
float abzaFogRayLength(float startY, float dirY, float rayLength) {
    float rise = dirY * rayLength;
    if (abs(rise) < 0.01) {
        return rayLength * exp(-max(startY + 0.5 * rise - ABZA_FOG_BASE, 0.0) / ABZA_FOG_FALLOFF_SCALED);
    }
    return (abzaFogHeightIntegral(startY + rise) - abzaFogHeightIntegral(startY)) / dirY;
}

// Distance to the farthest terrain drawn, where rays toward the sky end
float abzaFogFarthest() {
    #ifdef LOD
        return max(lodRenderDistance(), far);
    #else
        return far;
    #endif
}

// The light of the fog where one can't see through it, along worldDir, by the sky light and the weather (0 to 1) where it lies
vec3 abzaPlanetFogRadiance(vec3 worldDir, float skyLight, vec3 skyColor, float weather) {
    float LdotV = dot(worldDir, shadowDirection);
    vec3 fogLight = sunColor * (60.0 * SUNLIGHT_BRIGHTNESS * (1.0 - 0.5 * sqrt(weather)) * miePhase(LdotV, 0.4, 0.16));
    fogLight += skyColor * 0.8 + sunColor * (2.0 * ABZA_AMBIENT * SUNLIGHT_BRIGHTNESS);
    fogLight = fogLight * (skyLight * skyLight) + ABZA_FOG_GLOW;
    return abzaFogAlbedo() * fogLight * PLANET_FOG_BRIGHTNESS;
}

// Applies the fog over a stretch of a ray.
// startPos: its start relative to the camera; rayLength: blocks; share (0 to 1): how much of the fog there is there; skyLight
// (0 to 1): the sky light on it, without which only its own glow lights it; weather (0 to 1): along it; clouds: their share of
// the pixel, which has the fog before them alone, and their mean distance
vec3 abzaPlanetFog(vec3 color, vec3 startPos, vec3 worldDir, float rayLength, float share, float skyLight, vec3 skyColor, float weather, vec2 clouds) {
    float density = mix(ABZA_FOG_DENSITY_DRY, ABZA_FOG_DENSITY_WET, abzaHumidity) * PLANET_FOG_DENSITY * (1.0 + ABZA_FOG_RAIN * weather) * share;
    rayLength = min(rayLength, abzaFogFarthest());
    float startY = startPos.y + cameraPosition.y;
    float transmittance = exp(-density * abzaFogRayLength(startY, worldDir.y, rayLength));
    if (clouds.x > 0.0) {
        transmittance = mix(transmittance, exp(-density * abzaFogRayLength(startY, worldDir.y, clamp(clouds.y, 0.0, abzaFogFarthest()))), clouds.x);
    }
    return mix(abzaPlanetFogRadiance(worldDir, skyLight, skyColor, weather), color, transmittance);
}

#endif
