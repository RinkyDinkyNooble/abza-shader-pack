//
//  ABZA Shader: the ids blocks come in with, by block.properties: in the chunk meshes (mc_Entity), on block entities and items
//  drawn (blockEntityId, currentRenderedItemId), from Voxy (customId) and in the data of Shaders Companion's views and far
//  terrain. -1: a block that block.properties doesn't list. Needs settings/GlobalSettings.glsl
//

#ifndef ABZA_BLOCK_IDS_GLSL
#define ABZA_BLOCK_IDS_GLSL

// What the mod gives foliage that block.properties doesn't list, any mod's, while the pack names lamps_solid (its API.md,
// "Lamps"). For the light and the shadows of flashlights it is a plant (abzaGroundPlant), in all else a block without an id: so
// every id goes through abzaListedId where it comes in
#define ABZA_UNLISTED_FOLIAGE 8211

int abzaListedId(int id) {
    #ifdef ABZA_LAMPS_GROUND
        return id == ABZA_UNLISTED_FOLIAGE ? -1 : id;
    #else
        return id;
    #endif
}

// The same of a vertex attribute
float abzaListedId(float id) {
    #ifdef ABZA_LAMPS_GROUND
        return id == float(ABZA_UNLISTED_FOLIAGE) ? -1.0 : id;
    #else
        return id;
    #endif
}

// Plants whose shadows in flashlights fall on all but plants ("Ground-Cast Plant Shadows"), by the id as it comes in, before
// abzaListedId and before Terrain.vert makes another of it: unlisted foliage, thin plants and vines, and other blocks without an id
// whose face stands upright and diagonally, as crossed planes do (Shaders Companion's lamp_plants.glsl has the same). Leaves,
// azaleas and mangrove roots are none
bool abzaGroundPlant(int id, vec3 normal) {
    if (id < 0) {
        vec3 n = abs(normal);
        return n.y < 0.1 && n.x > 0.5 && abs(n.x - n.z) < 0.1;
    }
    return id == ABZA_UNLISTED_FOLIAGE || (id >= 16384 && (id & 0x0800) != 0) || id == 8198 || id == 8206 || id == 8207 || id == 8210;
}

#endif
