//
//  ABZA Shader: entity emission and texture coordinates for history
//

// 1 for ETF's emissive texture overlays (resource packs' _e.png textures), which ETF draws with block light 242;
// vanilla light reaches 240 at most. blockLight is the block-light coordinate divided by 240 (Textured.vert).
float abzaETFEmissive(float blockLight) {
    return float(blockLight > 241.0 / 240.0);
}

#if defined ENTITIES || defined HAND
    uniform int entityId;
#endif

// entity.properties: what is only a decal over the blocks under it, Zombie Awareness's blood and the round shadows Minecraft
// draws under entities. Oculus leaves those shadows out only while a world has a shadow pass, so without one (the Nether, the
// End, Umbra) they come, entities' in a held item's model too. The gbuffers' light and material aren't blended, so a decal
// would replace the block's, and a shadow is drawn at full light: the ground under it would glow. Textured.frag discards them.
#define ABZA_DECAL_ENTITY 10001

// colortex11 value of an entity fragment (text in the air and lightning, drawn with the same program, leave it 0): its texture coordinate wrapped 16 times across the texture (xy) and that value's change per pixel (zw, above 0)
vec4 abzaEntityCoord(vec2 coord) {
    return vec4(fract(coord * 16.0), fwidth(coord) * 16.0 + 1.0 / 65535.0);
}
