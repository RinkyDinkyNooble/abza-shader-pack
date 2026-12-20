//
//  ABZA Shader: ambient occlusion and crease shading from Shaders Companion's lattice ("World-Space Ambient
//  Occlusion"),
//  shared by Deferred12 (the screen) and deferred14 (the mirror views' lighting), so a surface seen in a mirror is
//  shaded as it is on screen
//

#ifndef ABZA_LATTICE_AO_GLSL
#define ABZA_LATTICE_AO_GLSL

// Ambient occlusion from the lattice (abza/lattice/Lattice.glsl) in place of VBAO's, where the lattice covers, with the
// contact shade from its detail
#ifdef LATTICE_AMBIENT_OCCLUSION
    #ifdef AMBIENT_OCCLUSION
        #define ABZA_LATTICE_AO
    #endif
#endif

// Share of the lattice's contact shade in its crease occlusion
const float ABZA_LATTICE_CONTACT_STRENGTH = 0.85;

// Crease occlusion from the lattice: its openness field (1 open, 0 closed in) and its detail's contact shade (0 to 1)
float abzaLatticeCrease(float openness, float contact) {
    float closed = clamp(1.0 - openness, 0.0, 1.0);
    return 1.0 - (1.0 - closed * closed) * (1.0 - ABZA_LATTICE_CONTACT_STRENGTH * contact);
}

// Share of light kept in a crease; share scales the strength
float abzaCreaseLight(float crease, float share) {
    return pow(max(1.0 - crease, 1e-3), CREASE_SHADING_STRENGTH * share);
}

#ifdef ABZA_LATTICE_AO
    #include "/abza/lattice/Lattice.glsl"

    // The lattice's ambient occlusion (1 - openness) and crease occlusion at a surface point relative to the camera with
    // a world-space normal, with the contact shade from its detail when contactShade and ABZA_LATTICE_CONTACT is defined
    // before this file (the screen's, abza/lighting/AO.glsl; the mirror views and the cube's reflections go without, and
    // their programs leave the detail's textures out). Returns the share the lattice answers: 1 within 18 blocks of the
    // camera, fading to 0 at 23 (the field's window reaches 24) and over the last 5 blocks of the lattice's own window,
    // past which the field isn't baked (64 blocks wide it ends nearer); 0 where no probe answers or without the field.
    float abzaLatticeOcclusionAt(vec3 pos, vec3 normal, bool contactShade, out float occlusion, out float crease) {
        occlusion = 0.0;
        crease = 0.0;
        if (!abzaLatticeStart() || !abzaLatticeFieldStart()) {
            return 0.0;
        }
        vec3 inWindow = pos + cameraPositionFract + vec3(cameraPositionInt - abzaLatticeMin);
        vec3 left = min(23.0 - abs(pos), min(inWindow, vec3(abzaLatticeSize) - inWindow));
        float share = clamp(min(min(left.x, left.y), left.z) / 5.0, 0.0, 1.0);
        if (share <= 0.0) {
            // (out of reach: the probes aren't read)
            return 0.0;
        }
        float openness = abzaLatticeOpenness(pos, normal);
        share = openness < 0.0 ? 0.0 : share;
        occlusion = 1.0 - openness;
        float contact = 0.0;
        #ifdef ABZA_LATTICE_CONTACT
            if (contactShade && share > 0.0 && abzaLatticeDetailStart()) {
                contact = abzaLatticeContact(pos, normal);
            }
        #endif
        crease = abzaLatticeCrease(openness, contact);
        return share;
    }
#endif

// What steady ambient occlusion leaves of a surface's ambient and direct light (abzaSurfaceLight's factors), for a
// surface point relative to the camera with a world-space normal: the lattice's occlusion and crease where it
// covers (no contact shade, see abzaLatticeOcclusionAt), 1 elsewhere or with the option off
void abzaLatticeShade(vec3 pos, vec3 normal, out float ambientShade, out float directShade) {
    ambientShade = 1.0;
    directShade = 1.0;
    #ifdef ABZA_LATTICE_AO
        float occlusion;
        float crease;
        float share = abzaLatticeOcclusionAt(pos, normal, false, occlusion, crease);
        ambientShade = (1.0 - occlusion * share) * abzaCreaseLight(crease * share, 1.0);
        directShade = abzaCreaseLight(crease * share, CREASE_SHADING_DIRECT);
    #endif
}

#endif
