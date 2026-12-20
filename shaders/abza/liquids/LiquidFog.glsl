//
//  ABZA Shader: the fog inside liquids and powder snow, seen from within or through their surface. A modded liquid's
//  (abza/liquids/Fluids.glsl) takes its colour from the fluid table, how far one sees in it, lit by its own glow or,
//  without one, by the light around the camera. Composite programs only (after libs/Atmosphere.glsl).
//

#ifndef ABZA_LIQUID_FOG_GLSL
#define ABZA_LIQUID_FOG_GLSL

#include "/abza/liquids/Fluids.glsl"

// The light a liquid's fog scatters toward the camera: its own glow (molten liquids as bright as lava's fog), else the
// sky and block light where the camera is
vec3 abzaLiquidFogLight(AbzaLiquid liquid, vec3 skyColor, float skyLight, float weather) {
    if (liquid.look == ABZA_FLUID_LOOK_MOLTEN) {
        return liquid.fog * LAVA_FOG_BRIGHTNESS * 10.0;
    }
    #ifdef FIX_LIQUID_RAIN_LIGHT
        vec3 ambient = abzaSkyFill(skyColor, sunColor, 0.25, weather) * abzaSkyFillWeather(weather);
    #else
        vec3 ambient = skyColor * 0.8 + sunColor * 0.5 * SUNLIGHT_BRIGHTNESS;
    #endif
    ambient = ambient * skyLight * skyLight + vec3(1.0, 0.55, 0.25) * 0.4 * eyeBrightnessSmooth.x / 240.0;
    return liquid.fog * (ambient + liquid.glow * 10.0);
}

// A path of distance blocks through a liquid: what it absorbs (about 95 % at its sight) and what it scatters
vec3 abzaLiquidFogTotal(vec3 color, AbzaLiquid liquid, float distance, vec3 skyColor, float skyLight, float weather) {
    float transmittance = exp(-3.0 * distance / liquid.sight - blindnessFactor * distance);
    return color * transmittance + abzaLiquidFogLight(liquid, skyColor, skyLight, weather) * (1.0 - transmittance);
}

// What fills a stretch of a ray: air, water, lava or powder snow, numbered as isEyeInWater does, or a modded liquid,
// this number plus its slot
#define ABZA_MEDIUM_AIR 0
#define ABZA_MEDIUM_WATER 1
#define ABZA_MEDIUM_LAVA 2
#define ABZA_MEDIUM_LIQUID 256

// What the camera is in
int abzaEyeMedium() {
    #ifdef COMPANION_FLUIDS
        int slot = abzaEyeLiquidSlot();
        if (slot > 0) {
            return ABZA_MEDIUM_LIQUID + slot;
        }
    #endif
    return isEyeInWater;
}

// Whether a medium is water or a modded liquid that looks like it
bool abzaLooksLikeWater(int medium) {
    #ifdef COMPANION_FLUIDS
        if (medium > ABZA_MEDIUM_LIQUID) {
            return abzaLiquid(medium - ABZA_MEDIUM_LIQUID).look == ABZA_FLUID_LOOK_WATER;
        }
    #endif
    return medium == ABZA_MEDIUM_WATER;
}

// The fog of a stretch of distance blocks through a medium other than air, over the colour behind it; skyLight and weather
// (0 to 1): the sky light and the weather there
vec3 abzaMediumFog(vec3 color, int medium, vec3 worldDir, float distance, vec3 skyColor, float skyLight, float weather) {
    #ifdef COMPANION_FLUIDS
        if (medium > ABZA_MEDIUM_LIQUID) {
            return abzaLiquidFogTotal(color, abzaLiquid(medium - ABZA_MEDIUM_LIQUID), distance, skyColor, skyLight, weather);
        }
    #endif
    if (medium == ABZA_MEDIUM_WATER) {
        return waterFogTotal(color, worldDir, skyColor, distance, skyLight, weather);
    }
    if (medium == ABZA_MEDIUM_LAVA) {
        return lavaFogTotal(color, distance);
    }
    return snowFogTotal(color, skyColor, distance, skyLight, weather);
}

#endif
