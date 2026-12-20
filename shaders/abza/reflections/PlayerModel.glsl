//
//  ABZA Shader: the player in world-space reflections, which Shaders Companion's cube leaves out (its camera is in their
//  head)
//

// The shadow pass records the model's quads (abzaPlayer), relative to the camera, and copies the skin (abzaSkin).
// Composite0 traces reflections through them where screen-space reflection misses.

#ifdef WORLD_REFLECTIONS
    #define ABZA_WSR_PLAYER
#endif

#ifdef ABZA_WSR_PLAYER
    #define ABZA_PLAYER_VERTICES 288

    layout(std430, binding = 1) buffer abzaPlayerBuffer {
        int abzaPlayerFrame;
        uint abzaPlayerLight;
        vec4 abzaPlayerVertices[ABZA_PLAYER_VERTICES];
        vec2 abzaPlayerCoords[ABZA_PLAYER_VERTICES];
    };

    #ifdef ABZA_WSR_WRITE
        layout(rgba8) uniform writeonly image2D abzaSkin;

        // (entityId and ABZA_PLAYER_ID: programs/gbuffers/Shadow.vert)
        // Records the local player's model (a 64 x 64 skinned player within 3 blocks of the camera, 288 vertices)
        // and copies the skin, 16 texels per vertex
        void abzaCapturePlayer(vec3 vertexPos, vec2 vertexCoord) {
            if (renderStage != MC_RENDER_STAGE_ENTITIES || entityId != ABZA_PLAYER_ID || textureSize(gtexture, 0) != ivec2(64)) {
                return;
            }
            vec3 worldPos = mat3(shadowModelViewInverse) * (gl_ModelViewMatrix * vec4(vertexPos, 1.0)).xyz + shadowModelViewInverse[3].xyz;
            if (dot(worldPos, worldPos) > 9.0) {
                return;
            }
            int vertex = gl_VertexID % ABZA_PLAYER_VERTICES;
            abzaPlayerVertices[vertex] = vec4(worldPos, 1.0);
            abzaPlayerCoords[vertex] = vertexCoord;
            if (vertex == 0) {
                abzaPlayerFrame = frameCounter;
                uvec2 light = uvec2(round(clamp(gl_MultiTexCoord1.st / 232.0 - 8.0 / 232.0, 0.0, 1.0) * 15.0));
                abzaPlayerLight = light.x | (light.y << 4);
            }
            for (int i = 0; i < 16; i++) {
                int index = vertex * 16 + i;
                if (index < 4096) {
                    ivec2 texel = ivec2(index & 63, index >> 6);
                    imageStore(abzaSkin, texel, texelFetch(gtexture, texel, 0));
                }
            }
        }
    #else
        #include "/abza/reflections/SurfaceLight.glsl"

        // The skin's copy, read as an image
        layout(rgba8) uniform readonly image2D abzaSkin;

        // Traces a ray against the recorded player model, nearer than maxLength
        bool abzaPlayerReflection(vec3 worldPos, vec3 worldDir, float maxLength, out vec4 playerColor) {
            playerColor = vec4(0.0);
            if (abzaPlayerFrame != frameCounter) {
                return false;
            }
            vec3 toBody = vec3(0.0, -0.8, 0.0) - worldPos;
            float along = dot(toBody, worldDir);
            if (along < -1.5 || dot(toBody, toBody) - along * along > 2.25) {
                return false;
            }
            float best = maxLength;
            vec3 bestNormal = vec3(0.0);
            vec3 bestAlbedo = vec3(0.0);
            for (int quad = 0; quad < ABZA_PLAYER_VERTICES / 4; quad++) {
                vec3 v0 = abzaPlayerVertices[quad * 4].xyz;
                vec3 edge1 = abzaPlayerVertices[quad * 4 + 1].xyz - v0;
                vec3 edge2 = abzaPlayerVertices[quad * 4 + 3].xyz - v0;
                vec3 normal = cross(edge1, edge2);
                float facing = dot(normal, worldDir);
                if (abs(facing) < 1e-8) {
                    continue;
                }
                float t = dot(normal, v0 - worldPos) / facing;
                if (t < 1e-3 || t >= best) {
                    continue;
                }
                vec3 offset = worldPos + worldDir * t - v0;
                vec2 quadPos = vec2(dot(offset, edge1) / max(dot(edge1, edge1), 1e-8), dot(offset, edge2) / max(dot(edge2, edge2), 1e-8));
                if (any(lessThan(quadPos, vec2(0.0))) || any(greaterThan(quadPos, vec2(1.0)))) {
                    continue;
                }
                vec2 coord0 = abzaPlayerCoords[quad * 4];
                vec2 coord = coord0 + quadPos.x * (abzaPlayerCoords[quad * 4 + 1] - coord0) + quadPos.y * (abzaPlayerCoords[quad * 4 + 3] - coord0);
                vec4 albedo = imageLoad(abzaSkin, clamp(ivec2(coord * 64.0), ivec2(0), ivec2(63)));
                if (albedo.a < 0.1) {
                    continue;
                }
                best = t;
                bestAlbedo = albedo.rgb;
                bestNormal = normalize(normal) * -sign(facing);
            }
            if (best >= maxLength) {
                return false;
            }
            float blockLevel = float(abzaPlayerLight & 15u) / 15.0;
            float skyLevel = float((abzaPlayerLight >> 4) & 15u) / 15.0;
            playerColor = vec4(pow(bestAlbedo, vec3(2.2)) * abzaSurfaceLight(blockLevel, skyLevel, worldPos + worldDir * best, bestNormal), best);
            return true;
        }
    #endif
#endif
