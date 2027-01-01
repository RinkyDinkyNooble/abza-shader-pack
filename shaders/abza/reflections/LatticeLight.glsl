//
//  ABZA Shader: the light of what Shaders Companion's lattice holds, as reflections find it off screen: a block's face, and
//  what can't be told of a ray past the lattice
//

#ifndef ABZA_LATTICE_LIGHT_GLSL
#define ABZA_LATTICE_LIGHT_GLSL

#include "/abza/lattice/Lattice.glsl"
#include "/abza/lattice/LatticeAO.glsl"
#include "/abza/reflections/SurfaceLight.glsl"
#include "/abza/reflections/ViewMaterial.glsl"

// Albedo taken for a surface found in the lattice where it holds no colours
#define ABZA_LATTICE_ALBEDO 0.3

// Colour of a light-emitting block found in the lattice where the cube doesn't show it: the block light's hue,
// halfway to white
vec3 abzaLatticeLampColor() {
    return 0.6 * mix(vec3(1.0), commonLightColor / max(commonLightColor.r, max(commonLightColor.g, max(commonLightColor.b, 1e-3))), 0.5);
}

// Block light and sky light (0 to 1) of a lattice cell
vec2 abzaLatticeLevels(uint cell) {
    return vec2(cell & 15u, (cell >> 4) & 15u) / 15.0;
}

// Light toward a reflection ray (worldDir) from a surface the lattice holds: its colour lit by the block and sky light in
// front of it (levels, 0 to 1; with its material class's values when it has one), plus the glow of a block that gives light:
// its own colour's where the lattice holds it (colours, abzaLatticeColours, not 0), as far terrain glows
vec3 abzaLatticeLit(vec3 hitPos, vec3 normal, vec3 worldDir, vec2 levels, uint hit, uint colours) {
    #ifdef ABZA_TEST_WHITE
        // Test only (tools/gltest): every surface sends out the same light, so a reflection is the share of its lobe that
        // meets one
        return vec3(1.0);
    #endif
    float emission = float((hit >> 8) & 15u) / 15.0;
    vec3 albedo = vec3(ABZA_LATTICE_ALBEDO);
    vec3 glow = emission * PBR_BRIGHTNESS * PI * abzaLatticeLampColor();
    if (colours != 0u) {
        albedo = abzaLatticeFaceColour(colours, normal.y > 0.5);
        glow = smoothstep(8.0 / 15.0, 14.0 / 15.0, emission) * PBR_BRIGHTNESS * PI * albedo;
    }
    float ambientShade;
    float directShade;
    abzaLatticeShade(hitPos, normal, ambientShade, directShade);
    #ifdef COMPANION_MATERIALS
        AbzaMaterial material;
        if (abzaViewMaterial(int((hit >> 16) & 0xFFFu), albedo, material)) {
            vec3 classed = abzaViewClassedLight(material, albedo, normal, worldDir, hitPos, levels.x, levels.y, false, ambientShade, directShade) + glow;
            #ifdef ABZA_LAMPS
                abzaCountLamps(classed);
            #endif
            return classed;
        }
    #endif
    vec3 light = abzaSurfaceLight(levels.x, levels.y, hitPos, normal, 0.0, false, ambientShade, directShade);
    #ifdef ABZA_LAMPS
        abzaCountLamps(light + glow / max(albedo, vec3(0.05)));
    #endif
    return albedo * light + glow;
}

vec3 abzaLatticeLit(vec3 hitPos, vec3 normal, vec3 worldDir, uint front, uint hit, uint colours) {
    return abzaLatticeLit(hitPos, normal, worldDir, abzaLatticeLevels(front), hit, colours);
}

// Where nothing tells what a ray reaches (worldPos a point of it, levels the block and sky light there): the share of
// it that is the sky, by the sky light and how steeply it climbs, and the light of the surfaces that are the rest,
// facing the ray and half in shadow
float abzaUnknownSky(vec3 worldPos, vec3 worldDir, vec2 levels, out vec3 rest) {
    rest = vec3(0.0);
    float sky = levels.y * smoothstep(-0.1, 0.35, worldDir.y);
    if (sky < 1.0) {
        rest = abzaAmbientLight(levels.x, levels.y, worldPos, -worldDir, false, abzaNightLight()) * ABZA_ROUGH_AMBIENT;
        #if defined SHADOW_AND_SKY && ABZA_DIRECT_LIGHT == 1
            rest += sunColor * abzaSunlight(abzaWeatherAt(worldPos)) * 0.5 * clamp(dot(-worldDir, shadowDirection), 0.1, 1.0) * levels.y * levels.y * abzaSurfaceCloudShadow(worldPos);
        #endif
        rest *= ABZA_LATTICE_ALBEDO;
    }
    return sky;
}

#endif
