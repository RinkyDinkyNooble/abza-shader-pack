//
//  Cinder Orbit (abza:cinder_orbit)
//

// Half-size of the star Ad Astra draws ("scale" in the world's planet renderer file)
#define ABZA_STAR_SCALE 6.0

// Texture Ad Astra draws the star with: 0 sun.png, 1 red_sun.png
#define ABZA_STAR_TEXTURE 1

// Direct light by day and by night
#define ABZA_DAY_LIGHT vec3(1.05, 0.82, 0.63)

#include "/abza/worlds/Orbit.glsl"
