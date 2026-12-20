//
//  ABZA Shader: what every program that writes a surface's data does with it, gbuffers and far terrain alike: its normal
//  turned toward the viewer, rain lying on it. Needs libs/GbufferData.glsl and libs/Common.glsl
//

#ifndef ABZA_SEEN_SURFACE_GLSL
#define ABZA_SEEN_SURFACE_GLSL

// A bumpy surface's normal, bent back toward the viewer where it turns away from them. viewDir: from the surface to the eye
vec3 abzaTowardViewer(vec3 normal, vec3 geoNormal, vec3 viewDir) {
    float NdotV = dot(normal, viewDir);
    vec3 edgeNormal = normal - viewDir * NdotV;
    float curveStart = dot(viewDir, geoNormal);
    curveStart += float(curveStart == 0.0) * 1e-6;
    float weight = clamp(curveStart - curveStart * exp(NdotV / curveStart - 1.0), 0.0, 1.0);
    weight = max(NdotV, curveStart) - weight;
    return viewDir * weight + edgeNormal * sqrt(max(1.0 - weight * weight, 0.0) / max(dot(edgeNormal, edgeNormal), 1e-20));
}

// Water's normal, flattened where a pixel covers much of it. viewDepthInv: 1 over its distance from the eye
vec3 abzaFlattenedFar(vec3 normal, vec3 geoNormal, vec3 viewDir, float viewDepthInv) {
    float near = viewDepthInv * dot(viewDir, geoNormal) * gbufferProjection[1].y * screenSize.y;
    return mix(geoNormal, normal, near / (near + 0.2));
}

// How wet this much rain (0 to 1) makes a face (RAIN_PUDDLE), 0 to 1: up is its world normal's y, porosity (0 to 1) what it
// soaks up, outdoor how much of the rain reaches it
float abzaPuddles(vec3 mcPos, float up, float porosity, float outdoor, float rain) {
    #if RAIN_PUDDLE == 1
        return clamp(up * 10.0 - 0.1, 0.0, 1.0) * outdoor * rain * (1.0 - porosity);
    #elif RAIN_PUDDLE == 2
        return groundWetStrength(mcPos, up, porosity, outdoor, rain);
    #else
        return 0.0;
    #endif
}

#endif
