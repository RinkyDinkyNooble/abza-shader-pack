//
//  ABZA Shader: the fog of a modded liquid (abza/liquids/Fluids.glsl), seen from inside it or through its surface: its colour
//  from the fluid table, how far one sees in it, lit by its own glow or, without one, by the light around the camera.
//  Composite programs only (after libs/Atmosphere.glsl and abza/liquids/WaterBehind.glsl).
//

#ifndef ABZA_LIQUID_FOG_GLSL
#define ABZA_LIQUID_FOG_GLSL

#include "/abza/liquids/Fluids.glsl"

// The light a liquid's fog scatters toward the camera: its own glow (molten liquids as bright as lava's fog), else the
// sky and block light where the camera is
vec3 abzaLiquidFogLight(AbzaLiquid liquid, vec3 skyColor, float skyLight) {
    if (liquid.look == ABZA_FLUID_LOOK_MOLTEN) {
        return liquid.fog * LAVA_FOG_BRIGHTNESS * 10.0;
    }
    vec3 ambient = (skyColor * 0.8 + sunColor * 0.5 * SUNLIGHT_BRIGHTNESS) * skyLight * skyLight
        + vec3(1.0, 0.55, 0.25) * 0.4 * eyeBrightnessSmooth.x / 240.0;
    return liquid.fog * (ambient + liquid.glow * 10.0);
}

// A path of distance blocks through a liquid: what it absorbs (about 95 % at its sight) and what it scatters
vec3 abzaLiquidFogTotal(vec3 color, AbzaLiquid liquid, float distance, vec3 skyColor, float skyLight) {
    float transmittance = exp(-3.0 * distance / liquid.sight - blindnessFactor * distance);
    return color * transmittance + abzaLiquidFogLight(liquid, skyColor, skyLight) * (1.0 - transmittance);
}

#ifdef COMPANION_FLUIDS
    // The modded liquid drawn as a translucent behind this pixel (its slot from gbuffers_water), 0 for water and others
    int abzaBehindLiquidSlot(ivec2 texel) {
        return int(texelFetch(colortex15, texel, 0).b + 0.5);
    }
#endif

#endif
