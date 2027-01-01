//
//  ABZA Shader: the lamps' storage buffer (abza/lighting/Lamps.glsl), which abza/lighting/LampKeep.comp fills
//

#ifndef ABZA_LAMP_DATA_GLSL
#define ABZA_LAMP_DATA_GLSL

#include "/abza/CompanionLink.glsl"

// The most lamps the mod hands over, and the texels along a side of a shadow map
#define ABZA_LAMPS_MOST 4
#define ABZA_LAMP_MAP 1024
// Those of each of the six faces in the map of a lamp that shines all round: x and -x, y and -y, z and -z side by side
#define ABZA_LAMP_FACE ivec2(512, 341)

// abzaLampsInfo: the info texture's rows of 5 texels, the head's first; from 25 on the same of the frame before; the last (over
// how many frames the lamps' light may be averaged now, how many lamps there were in the frame before, 0, 0). abzaLampsDepth: map
// after map, row after row, two texels a value: the distance along the lamp's direction of what its light meets first, over its
// reach, in 16 bits
//
// With ABZA_LAMPS_SUN the lowest bit of a beam's depth is 0 where the player's own model stands, and abzaLampsThrough holds two
// values a texel for the glass and the water before a beam's map: (the glass' distance as above, its colour's red and green), (the
// water's distance, the colour's blue and the root of the light its waves gather); 65535 where there is none
//
// With ABZA_LAMPS_GROUND ABZA_LAMPS_MOST maps more stand behind the maps in abzaLampsDepth: map m without plants is
// m + ABZA_LAMPS_MOST, for lamps that shine one way and while abzaLampsSolid says so. Plants are lit by these, so that no plant's
// outline falls on another; everything else by the first ones, with plants
layout(std430, binding = 5) buffer abzaLampsBuffer {
    vec4 abzaLampsInfo[51];
    uint abzaLampsDepth[];
};
#ifdef ABZA_LAMPS_SUN
    layout(std430, binding = 6) buffer abzaBeamsBuffer {
        uint abzaLampsThrough[];
    };
#endif
#define ABZA_LAMPS_BEFORE 25
#define ABZA_LAMPS_KEPT 50

#ifdef ABZA_LAMPS_GROUND
    // Whether the maps without plants are there
    bool abzaLampsSolid() {
        return abzaLampsInfo[1].z > 0.5;
    }
#endif

int abzaLampCount() {
    return abzaLinked(abzaLampsInfo[0].xy, ABZA_SC_LAMPS_MAGIC, ABZA_SC_LAMPS_PROTOCOL) ? min(int(abzaLampsInfo[0].z), ABZA_LAMPS_MOST) : 0;
}

#endif
