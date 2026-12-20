//
//  ABZA Shader: one fog: the light of the world-space fog (abza/sky/WorldFog.glsl), the fog of rain and the haze of clear
//  air, for the march (abza/sky/VolumetricLight.glsl) and for what no march covers (abza/sky/AirFog.glsl)
//
//  The haze is Sundial's (libs/Atmosphere.glsl, solidAtmosphereScattering) for clear air; the fog of rain is as dense as
//  Sundial's rain fog, but grey, and it lies where rain falls. All of it takes its light from the places a ray passes, so
//  wherever it is dense it has one colour, whatever lies behind it. A cloud (its mean distance, first-hit distance and cover)
//  ends the fog for its share of a pixel, which is hazed as the sky is and not by the land behind it. Needs
//  libs/Atmosphere.glsl, the settings of abza/sky/VolumetricSettings.glsl and skyColorUp.
//

#ifndef ABZA_WORLD_AIR_GLSL
#define ABZA_WORLD_AIR_GLSL

// Blocks of haze in front of the sky
#define ABZA_HAZE_SKY 1600.0

#ifdef ABZA_WORLD_FOG

#if defined SHADOW_AND_SKY && defined VOLUMETRIC_LIGHT

// Haze and rain in the world's fog; with "Atmosphere scattering fog" off neither
#ifdef ATMOSPHERE_SCATTERING_FOG
    #define ABZA_WORLD_AIR
#endif

// World Y from which the fog of rain thins out, up to where there is none: below the clouds
#define ABZA_RAIN_FULL 256.0
#define ABZA_RAIN_TOP 384.0
// The share of Composite14's rain bloom fog's density that the fog of rain has on top of the rain fog's
#define ABZA_RAIN_BLOOM_SHARE 0.2
// A cloud's share of a pixel ends the fog before it, but for this much of the fog at full weather: rain falls out of the
// cloud, and its fog fills it
#define ABZA_RAIN_IN_CLOUD 0.6
// Share of the sun's light that the rain takes from the air at full weather
#define ABZA_RAIN_DIM (1.0 - exp2(-RF_DENSITY * 4.0))

#ifdef ABZA_WORLD_AIR
    // The light clear air scatters toward the camera over depth blocks, where one can't see through it
    vec3 abzaAirLight(vec3 worldDir, float depth) {
        vec3 sunLightColor, moonLightColor;
        atmosphereAbsorptionDoubleSideLUT(abzaCameraRadius(), sunDirection.y, sunLightColor, moonLightColor);
        float LdotV = dot(worldDir, sunDirection);
        float g = mieG * (1.0 - exp2(-depth * 0.001));
        sunLightColor *= rayleighPhase(LdotV) + miePhase(LdotV, g, g * g);
        moonLightColor *= (rayleighPhase(-LdotV) + miePhase(-LdotV, g, g * g)) * mix(NIGHT_BRIGHTNESS, NIGHT_VISION_BRIGHTNESS, nightVision);
        return (sunLightColor + moonLightColor) * 30.0 * ABZA_DAY_LIGHT;
    }

    // The same in weather
    vec3 abzaRainLight(vec3 airLight, float weather) {
        return mix(airLight, skyColorUp * 0.25, sqrt(weather) * 0.99);
    }

    // Extinction per block of the fog of rain at a world Y, in weather 0 to 1
    float abzaRainExtinction(float worldY, float weather) {
        float thicker = (1.0 + RF_DENSITY * 5.0 * weather * weather) * (1.0 + RF_GROUND_EXTRA_DENSITY * 3.0 * weather);
        float drops = thicker * (1.0 + 10.0 * weather * exp(-worldY / 2000.0)) - 1.0;
        float density = (mieBeta * drops + 1.2e-5 * (thicker - 1.0)) * 3.4657359 * exp(-max(worldY + WORLD_BASIC_HEIGHT, 300.0) / mieScaledHeight);
        density += RAIN_BLOOM_FOG_DENSITY * ABZA_RAIN_BLOOM_SHARE * 0.0208 * weather * weather * exp2(-(worldY + WORLD_BASIC_HEIGHT) / 2000.0);
        return density * clamp((ABZA_RAIN_TOP - worldY) / (ABZA_RAIN_TOP - ABZA_RAIN_FULL), 0.0, 1.0);
    }

    // Whether the fog of rain lets through less than a thousandth of the light of a surface at a point (relative to the camera)
    bool abzaRainHides(vec3 pos) {
        if (wetness < 0.05 || isEyeInWater != 0 || !abzaFogKeptOn()) {
            return false;
        }
        float depth = 0.0;
        for (int i = 0; i < 4; i++) {
            vec3 at = pos * (float(i) + 0.5) * 0.25;
            depth += abzaRainExtinction(at.y + cameraPosition.y, abzaWeatherAt(at));
        }
        return depth * 0.25 * length(pos) > 6.9;
    }

    // The haze of clear air over a colour along depth blocks of a ray. open: how much of the way lies in outside air
    // (abzaWorldFogOpenAir); weather: the mean along it; cover: the clouds' share, hazed and lit as the sky is
    vec3 abzaWorldHaze(vec3 color, vec3 worldDir, float depth, float open, float weather, float cover) {
        vec2 originDensity = exp2(earthScaledHeight - abzaCameraRadius() / scaledHeight * 1.44269502);
        vec3 beta = 5.0 * (originDensity.x * rayleighBeta + originDensity.y * mieBeta);
        vec3 through = exp2(-depth * beta);
        if (cover > 0.0 && depth != ABZA_HAZE_SKY) {
            through = mix(through, exp2(-ABZA_HAZE_SKY * beta), cover);
            depth = mix(depth, ABZA_HAZE_SKY, cover);
        }
        vec3 light = abzaAirLight(worldDir, depth);
        if (weather >= ABZA_WEATHER_LEAST) {
            light = abzaRainLight(light, weather);
        }
        return mix(light * open * open, color, through);
    }
#endif

// The light on the fog along a view ray, set by abzaWorldFogLight: the sun's at fog one can't see through (forward mostly),
// the tint, the sky's in clear weather, a lamp's beside it, how much more fog the sun's light crosses than straight up, the
// light of clear air
vec3 abzaWFSunLight = vec3(0.0);
vec3 abzaWFSkyTint = vec3(1.0);
vec3 abzaWFSkyLight = vec3(0.0);
vec3 abzaWFLampLight = vec3(0.0);
float abzaWFOverhead = 1.0;
vec3 abzaWFAirLight = vec3(0.0);
// The extinction per block of the rain in the last abzaWorldFogScatter
float abzaWFRain = 0.0;

void abzaWorldFogLight(vec3 worldDir) {
    float LdotV = dot(worldDir, shadowDirection);
    abzaWFSkyTint = abzaMistTint() * abzaWFTint;
    abzaWFSunLight = sunColor * SUNLIGHT_BRIGHTNESS * abzaWFSkyTint * (mix(miePhase(LdotV, 0.55, 0.3025), 0.08, 0.35) * 45.0);
    abzaWFSkyLight = abzaSkyFill(skyColorUp, sunColor, 0.5, 0.0) * abzaWFSkyTint;
    abzaWFLampLight = commonLightColor * abzaWFLampGlow * abzaWFSkyTint;
    abzaWFOverhead = 0.5 / max(shadowDirection.y, 0.25);
    #ifdef ABZA_WORLD_AIR
        if (wetness >= ABZA_WEATHER_LEAST) {
            abzaWFAirLight = abzaAirLight(worldDir, ABZA_HAZE_SKY);
        }
    #endif
}

// The sky's light on fog in this weather (0 to 1), after abzaWorldFogLight
vec3 abzaWorldFogSky(float weather) {
    return weather < ABZA_WEATHER_LEAST ? abzaWFSkyLight
        : abzaSkyFill(skyColorUp, sunColor, 0.5, weather) * abzaSkyFillWeather(weather) * abzaWFSkyTint;
}

// All fog at a point of the land (abzaWorldFogLand) with the light and air of place (abzaWorldFogPlace), sun the share of
// sunlight that reaches it: the light it scatters toward the camera times its extinction (rgb) and its extinction per block
// (a). stepLength and rise as abzaWorldFogDensity takes them.
vec4 abzaWorldFogScatter(vec3 pos, vec4 land, vec4 place, vec3 sun, float stepLength, float rise) {
    vec4 result = vec4(0.0);
    abzaWFRain = 0.0;
    float weather = wetness * land.w;
    vec3 lamp = abzaWFLampLight * abzaLightCurve(place.y, VANILLA_BLOCK_LIGHT_FADE);
    #ifdef VOLUMETRIC_FOG
        float over;
        vec4 fog = abzaWorldFogDensity(pos, land, place.z, stepLength, rise, over);
        if (fog.a > 0.0) {
            vec3 sky = abzaWorldFogSky(weather);
            vec3 light = abzaWFSunLight * (1.0 - ABZA_RAIN_DIM * weather) * sun * exp(-over * abzaWFOverhead) + sky * (place.x * place.x) * exp(-0.3 * over) + lamp;
            result = vec4(light * fog.rgb, fog.a);
        }
    #endif
    #ifdef ABZA_WORLD_AIR
        if (weather >= ABZA_WEATHER_LEAST && place.w > 0.0) {
            float rain = abzaRainExtinction(pos.y + cameraPosition.y, weather) * place.w;
            result += vec4((abzaRainLight(abzaWFAirLight, weather) * place.w + lamp) * rain, rain);
            abzaWFRain = rain;
        }
    #endif
    return result;
}

#endif

// A march ends where fog lets through less than a hundredth: from a twentieth down, what it still lets through goes to none
// there and its light makes up for it, so nothing behind dense fog leaves an outline in it
void abzaWorldFogClose(inout vec3 light, inout float through) {
    if (through < 0.05) {
        float left = max(through - 0.01, 0.0) * 1.25;
        light *= (1.0 - left) / (1.0 - through);
        through = left;
    }
}

#ifdef ABZA_WF_BRIEF
    // The part of a stretch of a ray one sees: to its end, and for the clouds' share (clouds: it and their mean distance) to them
    float abzaWorldFogSeenLength(float rayLength, vec2 clouds) {
        return mix(rayLength, clamp(clouds.y, 0.0, rayLength), clouds.x);
    }

    // The haze of the air and the planets' fog over a stretch of a ray, without what the march draws: start (relative to the
    // camera), the stretch's length, or sky where it ends in the sky; open (abzaWorldFogOpenAir); clouds: their share and their
    // mean distance along the stretch. Where nothing marches, Sundial's haze holds the rain, by the mean weather along the ray.
    vec3 abzaWorldEyeFog(vec3 color, vec3 start, vec3 worldDir, float rayLength, bool sky, float open, vec2 clouds) {
        float depth = sky ? ABZA_HAZE_SKY : rayLength;
        float weather = abzaRayWeather(start, worldDir, mix(depth, ABZA_HAZE_SKY, clouds.x));
        #ifdef ABZA_WORLD_AIR
            color = abzaWorldHaze(color, worldDir, depth, open, weather, clouds.x);
        #elif defined ATMOSPHERE_SCATTERING_FOG && defined SHADOW_AND_SKY
            float mie = 0.000021 * (1.0 + 10.0 * weather * exp(-cameraPosition.y / 2000.0));
            color = solidAtmosphereScattering(color, worldDir, skyColorUp, sky ? depth : depth * (1.0 + RF_GROUND_EXTRA_DENSITY * 3.0 * weather), open, weather, mie);
        #endif
        rayLength = sky ? ABZA_SKY_BLOCKS : rayLength;
        #ifdef ABZA_PLANET_FOG
            color = abzaPlanetFog(color, start, worldDir, rayLength, open, ABZA_SKYLIGHT == 0 ? 1.0 : open, skyColorUp, weather, clouds);
        #endif
        return color * airAbsorption(rayLength);
    }

    // The blocks of a ray within a level slab: high the height of the stretch's start over the slab's middle, slope how much
    // it rises a block, to the stretch's length, reach half the slab's thickness
    float abzaWorldFogSlab(float high, float slope, float to, float reach) {
        float steep = abs(slope) < 1e-3 ? 1e-3 : slope;
        vec2 cuts = (vec2(-reach, reach) - high) / steep;
        return max(min(max(cuts.x, cuts.y), to) - max(min(cuts.x, cuts.y), 0.0), 0.0);
    }

    // Haze, the planets' fog, the world's fog and rain over a stretch of a ray, for reflections and for what one sees through
    // glass: start (relative to the camera), the stretch's length, or toSky where it ends in the sky; air: how much outside
    // air reaches its start (0 to 1; used with ABZA_WF_KEPT_MAP); clouds as abzaWorldEyeFog takes them; noise 0 to 1.
    // Without a march: each layer is a level slab over the ground, even on the mean, crossed by the ray's first blocks and by
    // the rest; one shadow sample lights all of it.
    vec3 abzaWorldFogBrief(vec3 color, vec3 start, vec3 worldDir, float rayLength, bool toSky, float air, vec2 clouds, float noise) {
        rayLength = min(rayLength, 60000.0);
        float open = abzaWorldFogOpenAir(start, worldDir, abzaWorldFogSeenLength(toSky ? ABZA_HAZE_SKY : rayLength, clouds), 1.0, air);
        #ifdef ABZA_WF_KEPT_MAP
            // What a ray ends on lies in the air its start lies in
            open *= toSky ? 1.0 : air;
        #endif
        color = abzaWorldEyeFog(color, start, worldDir, rayLength, toSky, open, clouds);
        #if defined SHADOW_AND_SKY && defined VOLUMETRIC_LIGHT
        bool raining = wetness >= ABZA_WEATHER_LEAST;
        if ((abzaWFLayers == 0 && !raining) || open < 0.01) {
            return color;
        }
        float startY = start.y + cameraPosition.y;
        float most = min(rayLength, ABZA_WF_MAP_FADE);
        // The first blocks, over the ground from the start's to that at their end, and the rest over the latter
        float first = min(most, 160.0);
        float rest = most - first;
        vec4 here = abzaWorldFogLand(start);
        vec3 ahead = start + worldDir * first;
        vec4 there = abzaWorldFogLand(ahead);
        float aheadY = startY + worldDir.y * first;
        vec4 fog = vec4(0.0);
        // Optical depth of the fog's upper half over its own middle, for the sun
        abzaWorldFogLight(worldDir);
        float weather = wetness * mix(here.w, there.w, 0.5);
        vec3 sky = abzaWorldFogSky(weather);
        vec3 sun = abzaWFSunLight * (1.0 - ABZA_RAIN_DIM * weather);
        #if ABZA_DIRECT_LIGHT == 1
            vec3 shadowCoord = worldPosToShadowCoord(start + worldDir * (min(most, 48.0) * noise));
            if (all(lessThan(abs(shadowCoord - vec3(vec2(0.75), 0.5)), vec3(vec2(0.25), 0.5)))) {
                sun *= textureLod(shadowtex0, shadowCoord, 0.0);
            }
        #endif
        #ifdef VOLUMETRIC_FOG
            if (abzaWFLayers > 0 && min(startY, startY + worldDir.y * most) < max(abzaWorldFogTop(here), abzaWorldFogTop(there))) {
                abzaWorldFogStyles(ahead);
                vec4 land = mix(here, there, 0.5);
                vec4 weights = abzaWFWeights[0];
                for (int s = 0; s < abzaWFStyles; s++) {
                    float weight = weights.x;
                    weights = abzaWorldFogNextStyle(weights, s);
                    if (weight < 0.02) {
                        continue;
                    }
                    for (int l = 0; l < abzaWFLayers; l++) {
                        vec4 lies = ABZA_WF_LAYER(l * 4, s);
                        if (lies.x == 0.0) {
                            break;
                        }
                        vec4 wet = ABZA_WF_LAYER(l * 4 + 1, s);
                        int from = int(lies.x) & 3;
                        vec2 values = abzaWorldFogLayer(lies, wet.w, land, weight);
                        float extinction = values.x;
                        if (extinction < 1e-5) {
                            continue;
                        }
                        // (patches, swell, size, soft): what its gaps and soft edges leave on the mean
                        vec4 form = ABZA_WF_LAYER(l * 4 + 2, s);
                        float reach = lies.z * ABZA_WF_MASS;
                        vec2 middle = from == ABZA_WF_FROM_LAND ? vec2(here.y, there.y) + lies.y : vec2(lies.y);
                        if (from == ABZA_WF_FROM_HOLLOWS) {
                            // From the ground up to its depth there
                            reach = 0.5 * values.y;
                            middle = vec2(here.y, there.y) + reach;
                            reach *= 1.15 - 0.45 * form.w;
                        }
                        else {
                            extinction *= (1.0 - 0.45 * form.w) / ABZA_WF_MASS;
                        }
                        extinction *= 0.85 * clamp(1.25 - form.x, 0.1, 1.0);
                        float crossed = abzaWorldFogSlab(startY - middle.x, (aheadY - middle.y - startY + middle.x) / max(first, 0.1), first, reach)
                            + abzaWorldFogSlab(aheadY - middle.y, worldDir.y, rest, reach);
                        float over = extinction * reach;
                        fog += vec4((sun * exp(-over * abzaWFOverhead) + sky * exp(-0.3 * over)) * wet.rgb * abzaWFBiome, 1.0) * (extinction * crossed);
                    }
                }
            }
        #endif
        #ifdef ABZA_WORLD_AIR
            if (raining) {
                float rise = worldDir.y > 0.0 ? max(ABZA_RAIN_TOP - aheadY, 0.0) / worldDir.y : rest;
                float farReach = min(rest, rise);
                float farWeather = farReach > 1.0 ? abzaWeatherAt(ahead + worldDir * (farReach * mix(0.2, 0.7, noise))) : 0.0;
                float nearRain = 0.5 * (abzaRainExtinction(startY, wetness * here.w) + abzaRainExtinction(aheadY, wetness * there.w)) * first;
                float farRain = abzaRainExtinction(aheadY + 0.5 * worldDir.y * farReach, farWeather) * farReach;
                fog += vec4(abzaRainLight(abzaWFAirLight, weather) * nearRain + abzaRainLight(abzaWFAirLight, farWeather) * farRain, nearRain + farRain);
            }
        #endif
        fog *= open * open;
        if (fog.a > 1e-4) {
            // (blindness swallows the fog's light on the way as well)
            float swallowed = fog.a + blindnessFactor * most;
            color = color * exp(-fog.a) + fog.rgb / swallowed * (1.0 - exp(-swallowed));
        }
        #endif
        return color;
    }
#endif

#endif

#endif
