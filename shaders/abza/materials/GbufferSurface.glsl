//
//  ABZA Shader: the steps Terrain.frag and Textured.frag share: where in its texture a pixel lies, with parallax, the
//  texture's colour and normal there, rain on the surface and the drops' rings on it. Needs libs/Parallax.glsl and
//  abza/liquids/RainCover.glsl
//

#ifndef ABZA_GBUFFER_SURFACE_GLSL
#define ABZA_GBUFFER_SURFACE_GLSL

#include "/abza/materials/SeenSurface.glsl"

// A surface's data before its texture and material are known. materialID: one of libs/Materials.glsl's
GbufferData abzaBareSurface(vec4 albedo, vec2 lightmap, vec3 geoNormal, float materialID) {
    GbufferData data;
    data.albedo = albedo;
    data.normal = geoNormal;
    data.geoNormal = geoNormal;
    data.lightmap = lightmap;
    data.smoothness = 0.0;
    data.metalness = 0.0;
    data.porosity = 0.0;
    data.emissive = 0.0;
    data.materialID = materialID;
    data.parallaxOffset = 0.0;
    data.depth = 0.0;
    return data;
}

// Where in its texture a pixel lies. at: its coordinate, moved by abzaParallax; dx and dy: what that changes by from pixel to
// pixel; scale: and from block to block; size and texel: the texture's size in texels, and 1 over it; range: the sprite's
// corner and size in the atlas; perSprite: 1 over that size; filtering: anisotropicOffsetLod's axis and level
struct AbzaTexturePlace {
    vec2 at;
    vec2 dx;
    vec2 dy;
    vec2 scale;
    vec2 size;
    vec2 texel;
    vec4 range;
    vec2 perSprite;
    vec3 filtering;
};

AbzaTexturePlace abzaTexturePlace(vec2 coord, vec2 dx, vec2 dy, vec2 scale, vec4 range) {
    AbzaTexturePlace place;
    place.at = coord;
    place.dx = dx;
    place.dy = dy;
    #if SR_ENABLE
        place.dx *= renderScale.x;
        place.dy *= renderScale.y;
    #endif
    place.scale = scale;
    place.size = vec2(textureSize(gtexture, 0));
    place.texel = 1.0 / place.size;
    place.range = range;
    // (one that changes over the face is no sprite's)
    if (fwidth(range.x) + fwidth(range.y) > 1e-7) {
        place.range = vec4(0.0, 0.0, 1.0, 1.0);
    }
    place.perSprite = 1.0 / place.range.zw;
    place.filtering = anisotropicOffsetLod(place.size, place.texel, place.dx, place.dy, place.perSprite);
    return place;
}

#ifdef PARALLAX
    // Moves a pixel's place to where the eye meets the texture's relief and returns how deep that lies (0 to 1). side: with
    // VOXEL_PARALLAX the normal of the raised texel's side met there, in the surface's axes (unchanged where it is none)
    float abzaParallax(inout AbzaTexturePlace place, vec3 viewPos, mat3 tbnMatrix, inout vec3 side) {
        float depth = 0.0;
        #ifdef VOXEL_PARALLAX
            place.at = perPixelParallax(place.at, viewPos, tbnMatrix, place.scale, place.size, place.texel, place.range, side, depth);
        #else
            place.at = calculateParallax(place.at, viewPos, tbnMatrix, place.scale, place.range, place.perSprite, place.size, place.texel, depth);
        #endif
        return depth;
    }
#endif

vec4 abzaTextureColour(AbzaTexturePlace place) {
    #if ANISOTROPIC_FILTERING_QUALITY > 0 && !defined PARTICLE && !defined MC_ANISOTROPIC_FILTERING
        return anisotropicFilter(place.at, place.filtering.xy, place.filtering.z, place.range, place.perSprite,
            place.texel * place.perSprite);
    #else
        return textureGrad(gtexture, place.at, place.dx, place.dy);
    #endif
}

#ifdef MC_NORMAL_MAP
    // The normal map there; the occlusion it holds darkens the colour (LABPBR_TEXTURE_AO)
    vec4 abzaNormalTexel(AbzaTexturePlace place, inout vec4 albedo) {
        vec4 texel = textureLod(normals, place.at, place.filtering.z - 1.0);
        #ifdef LABPBR_TEXTURE_AO
            albedo.rgb *= pow(texel.b, 1.0 / 2.2);
        #endif
        return texel;
    }
#endif

// Rain on an opaque surface at worldPos (relative to the camera): darkens what soaks it up, smooths what it wets.
// puddles: whether it lies on the surface; isWater: the surface is water. Returns how wet it is
float abzaRainOn(inout GbufferData data, vec3 worldPos, bool puddles, bool isWater) {
    float wet = 0.0;
    float rain = abzaRainAt(worldPos);
    if (rain > 0.0) {
        vec3 worldNormal = mat3(gbufferModelViewInverse) * data.geoNormal;
        float porosity = data.porosity * 255.0 / 64.0;
        porosity *= step(porosity, 1.0);
        float outdoor = abzaRainOutdoor(clamp(15.0 * data.lightmap.y - 14.0, 0.0, 1.0), worldPos, worldNormal);

        float soaked = porosity * outdoor * rain;
        data.albedo.rgb = pow(data.albedo.rgb, vec3(1.0 + soaked)) * (1.0 - 0.2 * soaked);
        if (isWater) {
            wet = outdoor * clamp(abs(worldNormal.y) * 10.0 - 0.1, 0.0, 1.0);
        }
        else if (puddles) {
            wet = abzaPuddles(worldPos + cameraPosition, worldNormal.y, porosity, outdoor, rain);
        }
        data.smoothness += (1.0 - data.smoothness) * wet;
    }
    return wet;
}

// The drops' rings on a wet surface, as a normal in its axes
vec3 abzaRainRipples(vec3 mcPos, float viewDepthInv) {
    vec3 ripples = vec3(0.0, 0.0, 1.0);
    #ifdef RAIN_RIPPLES
        ripples = rainRippleNormal(mcPos);
        ripples.xy *= viewDepthInv / (viewDepthInv + 0.1 * RIPPLE_FADE_SPEED);
    #endif
    return ripples;
}

#ifdef MC_NORMAL_MAP
    // The normal of the side of a texel that stands out of a parallax texture, in the surface's own axes: by the heights
    // (the normal map's alpha) a little to every side of texcoord. range: the sprite's place in the atlas
    vec3 abzaTexelSide(vec2 texcoord, vec4 range, vec2 quadSize, vec2 quadTexelSize, float lod) {
        const float eps = 1e-4;
        vec2 coord = (texcoord - range.xy) * quadSize;
        float right = textureLod(normals, clampCoordRange(coord + vec2(eps * quadTexelSize.x, 0.0), range), lod).a;
        float left = textureLod(normals, clampCoordRange(coord - vec2(eps * quadTexelSize.x, 0.0), range), lod).a;
        float above = textureLod(normals, clampCoordRange(coord + vec2(0.0, eps * quadTexelSize.y), range), lod).a;
        float below = textureLod(normals, clampCoordRange(coord - vec2(0.0, eps * quadTexelSize.y), range), lod).a;
        return vec3(left - right, below - above, step(abs(left - right) + abs(below - above), 1e-3));
    }
#endif

#if defined PARALLAX && (defined VOXEL_PARALLAX || defined PARALLAX_BASED_NORMAL)
    #define ABZA_RELIEF_NORMALS

    // Whether the relief gives a pixel's normal: the eye met it below the surface (depth, side: abzaParallax's), with
    // VOXEL_PARALLAX on a texel's side
    bool abzaOnRelief(float depth, vec3 side) {
        bool on = depth > 0.0;
        #ifdef VOXEL_PARALLAX
            on = on && side.z < 0.5;
        #endif
        return on;
    }

    // The relief's normal, in view space: less of it the more texels a pixel covers. ripples: the drops' rings on it, where it
    // is wet (0 to 1)
    vec3 abzaReliefNormal(AbzaTexturePlace place, mat3 tbnMatrix, vec3 side, vec3 ripples, float wet) {
        vec3 normal;
        #ifdef VOXEL_PARALLAX
            normal = tbnMatrix * side;
        #else
            vec2 quadTexelSize = place.texel * place.perSprite;
            #ifdef SMOOTH_PARALLAX
                normal = heightBasedNormal(normals, place.at, place.range, quadTexelSize, place.size, place.size * place.scale);
            #else
                normal = abzaTexelSide(place.at, place.range, place.perSprite, quadTexelSize, place.filtering.z - 1.0);
            #endif
            normal = normalize(tbnMatrix * mix(normal, ripples, wet));
        #endif
        vec4 texels = vec4(place.dx * place.size, place.dy * place.size);
        return normalize(mix(tbnMatrix[2], normal, clamp(inversesqrt(dot(texels, texels)), 0.0, 1.0)));
    }
#endif

// The texture's normal in the surface's axes, texel from abzaNormalTexel, with the drops' rings where it is wet (0 to 1)
vec3 abzaTextureNormal(AbzaTexturePlace place, vec4 texel, vec3 ripples, float wet) {
    vec3 normal = vec3(0.0, 0.0, 1.0);
    #ifdef SMOOTH_NORMAL
        texel = bilinearNormalSample(normals, place.at, place.range, place.texel * place.perSprite, place.size);
    #endif
    #ifdef MC_NORMAL_MAP
        normal = NORMAL_FORMAT(texel.xyz);
        normal.xy *= NORMAL_STRENGTH;
    #endif
    return mix(normal, ripples, wet);
}

#endif
