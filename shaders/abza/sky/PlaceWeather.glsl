//
//  ABZA Shader: the weather where a place is, from Shaders Companion's fog data (the mod's API.md, "Fog", fog protocol 3):
//  whether rain or snow falls there comes from the biomes around it, not from the biome the camera is in. Whatever is shaded
//  takes the weather of its own place (abzaWeatherAt, abzaRainAt) and hands it on; weatherStrength, rainyStrength and
//  rainyMieBeta are the camera's. Without the mod or with "World-Space Fog" off every place has those. Included by
//  libs/Uniform.glsl.
//
//  A compute pass (abza/sky/FogKeep.comp, deferred_b) keeps the mod's fog info and a coarse copy of its fog map in a storage
//  buffer, which takes no texture unit: programs whose stub defines ABZA_PLACE_WEATHER read it. Programs before that pass
//  (the gbuffers, deferred_a) read the frame before's.
//

#ifndef ABZA_PLACE_WEATHER_GLSL
#define ABZA_PLACE_WEATHER_GLSL

#ifdef ABZA_WORLD_FOG
    uniform float wetness;
    // The share of the level's rain that falls where the camera is, 0 to 1, plus 1, from the mod's map; 0 where the mod
    // doesn't set it
    uniform float scRainHere;

    // The weather where the camera is, 0 to 1, in place of the uniforms
    float abzaCameraWeather = scRainHere >= 1.0 ? wetness * (scRainHere - 1.0) : weatherStrength;
    float abzaCameraMie = scRainHere >= 1.0 ? 0.000021 * (1.0 + 10.0 * wetness * (scRainHere - 1.0) * exp(-cameraPosition.y / 2000.0)) : rainyMieBeta;
    #define weatherStrength abzaCameraWeather
    #define rainyMieBeta abzaCameraMie

    #ifdef ABZA_PLACE_WEATHER
        #include "/abza/WorldPlace.glsl"
        #include "/abza/CompanionLink.glsl"

        #define ABZA_FOG_KEPT
        // Weather weaker than this counts as none
        #define ABZA_WEATHER_LEAST 0.001
        // How far from the map's centre it is read (blocks)
        #define ABZA_FOG_MAP_REACH 3600.0
        // The kept map: cells a side, blocks a cell, values a cell
        #define ABZA_FOG_KEPT_SIDE 256
        #define ABZA_FOG_KEPT_CELL 32.0

        // abzaFogKeptInfo: the info texture's rows, 24 texels each. abzaFogKeptCells, a plane of cells after another:
        // 0 (falls, its snow, falls softened far, how much fog the place collects), 1 (the mist's top, the ground) as half
        // floats, 2 and 3 the styles' weights over ABZA_FOG_KEPT_WEIGHT, 4 (the biomes' tint, moisture)
        #define ABZA_FOG_KEPT_WEIGHT 4.0
        layout(std430, binding = 7) buffer abzaFogKeptBuffer {
            vec4 abzaFogKeptInfo[216];
            uint abzaFogKeptCells[];
        };

        // False without the mod, while it has no map yet, or in a dimension it leaves to the pack
        bool abzaFogKeptOn() {
            return abzaLinked(abzaFogKeptInfo[0].xy, ABZA_SC_FOG_MAGIC, ABZA_SC_FOG_PROTOCOL) && abzaFogKeptInfo[0].z == 1.0;
        }

        // Four neighbouring cells (world x and z, kept within the map's reach) and their weights
        ivec4 abzaFogKeptAt(vec2 world, out vec4 weights) {
            vec2 centre = abzaFogKeptInfo[3].xy;
            vec2 from = (centre + clamp(world - centre, -ABZA_FOG_MAP_REACH, ABZA_FOG_MAP_REACH)) / ABZA_FOG_KEPT_CELL - 0.5;
            vec2 corner = floor(from);
            vec2 part = from - corner;
            weights = vec4((1.0 - part.x) * (1.0 - part.y), part.x * (1.0 - part.y), (1.0 - part.x) * part.y, part.x * part.y);
            ivec4 cells = (ivec2(corner).xyxy + ivec4(0, 0, 1, 1)) & (ABZA_FOG_KEPT_SIDE - 1);
            return cells.xzxz + cells.yyww * ABZA_FOG_KEPT_SIDE;
        }

        vec4 abzaFogKeptRead(ivec4 cells, vec4 weights, int plane) {
            cells += plane * ABZA_FOG_KEPT_SIDE * ABZA_FOG_KEPT_SIDE;
            return unpackUnorm4x8(abzaFogKeptCells[cells.x]) * weights.x + unpackUnorm4x8(abzaFogKeptCells[cells.y]) * weights.y
                + unpackUnorm4x8(abzaFogKeptCells[cells.z]) * weights.z + unpackUnorm4x8(abzaFogKeptCells[cells.w]) * weights.w;
        }

        // What falls at a place while it rains (world x and z): (rain or snow 0 to 1, the part of it that is snow, the first
        // softened far, how much fog the place collects)
        vec4 abzaFallsAt(vec2 world) {
            vec4 weights;
            ivec4 cells = abzaFogKeptAt(world, weights);
            return abzaFogKeptRead(cells, weights, 0);
        }

        // The weather at a point (relative to the camera), 0 to 1: rain and snow, and the rain alone
        float abzaWeatherAt(vec3 pos) {
            return wetness >= ABZA_WEATHER_LEAST && abzaFogKeptOn() ? wetness * abzaFallsAt(abzaWorldXZ(pos.xz)).x : weatherStrength;
        }

        float abzaRainAt(vec3 pos) {
            if (wetness >= ABZA_WEATHER_LEAST && abzaFogKeptOn()) {
                vec4 falls = abzaFallsAt(abzaWorldXZ(pos.xz));
                return wetness * max(falls.x - falls.y, 0.0);
            }
            return rainyStrength;
        }

        // The mean weather along a ray
        float abzaRayWeather(vec3 start, vec3 worldDir, float rayLength) {
            if (wetness >= ABZA_WEATHER_LEAST && abzaFogKeptOn()) {
                vec2 world = abzaWorldXZ(start.xz);
                vec2 along = worldDir.xz * min(rayLength, ABZA_FOG_MAP_REACH);
                float falls = 0.0;
                for (int i = 0; i < 4; i++) {
                    falls += abzaFallsAt(world + along * (float(i) + 0.5) * 0.25).x * 0.25;
                }
                return wetness * falls;
            }
            return weatherStrength;
        }

        // The weather over a place (world x and z) as the clouds above it take it
        float abzaCloudWeatherAt(vec2 world) {
            return wetness >= ABZA_WEATHER_LEAST && abzaFogKeptOn() ? wetness * abzaFallsAt(world).z : weatherStrength;
        }
    #endif
#endif

#ifndef ABZA_FOG_KEPT
    float abzaWeatherAt(vec3 pos) {
        return weatherStrength;
    }

    float abzaRainAt(vec3 pos) {
        return rainyStrength;
    }

    #define abzaCloudWeatherAt(world) weatherStrength
#endif

#endif
