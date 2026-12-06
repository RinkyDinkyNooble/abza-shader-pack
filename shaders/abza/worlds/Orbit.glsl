//
//  ABZA Shader: what every orbit shares, included by each orbit's file after its own settings (abza/World.glsl fills
//  in the rest)
//

// No air and no clouds
#define ABZA_AIR 0
#define ABZA_CLOUDS 0

// Direct light by day and by night, and the sunlight part of the sky-light fill
#ifndef ABZA_DAY_LIGHT
    #define ABZA_DAY_LIGHT vec3(1.05)
#endif
#define ABZA_AMBIENT 0.35

// Lowest scene brightness exposure adapts to
#define ABZA_DARK_FLOOR 0.006
