//
//  ABZA Shader: drops on the camera's lens after leaving a liquid; drops of a molten liquid glow and cool to a dark
//  crust. With Shaders Companion the drops and the trails they leave come from its simulation (the fluid table's rows
//  5 to 31, listed per tile of a 48 x 27 grid: the mod's LensDrops); without it, cells of drops that cling, slide down
//  shrinking and dry (later and slower in thicker liquids), for water and lava from isEyeInWater, timed by
//  abzaLensWater and abzaLensLava (shaders.properties), which halve every 2 seconds after leaving. The final program
//  only (reads colortex0, the finished picture).
//

#ifndef ABZA_LENS_DROPS_GLSL
#define ABZA_LENS_DROPS_GLSL

#ifndef SETTINGS
    #include "/settings/GlobalSettings.glsl"
#endif
#include "/abza/liquids/Fluids.glsl"

uniform float abzaLensWater;
uniform float abzaLensLava;

// The liquid on the lens: seconds since leaving it, seconds spent in it, its colour (linear), opacity, thickness
// (times water's) and heat (kelvin), and whether Shaders Companion simulates its drops
struct AbzaLensLiquid {
    float seconds;
    float stayed;
    vec3 tint;
    float opacity;
    float viscosity;
    float heat;
    bool simulated;
};

// False while nothing is on the lens (in a liquid, or never left one, or its drops are off)
bool abzaLensLiquid(out AbzaLensLiquid lens) {
    lens = AbzaLensLiquid(-1.0, 10.0, vec3(1.0), 0.0, 1.0, 300.0, false);
    if (isEyeInWater != 0) {
        return false;
    }
    #ifdef COMPANION_FLUIDS
        if (abzaFluidsReady()) {
            vec4 camera = texelFetch(scFluids, ivec2(1, 0), 0);
            vec4 last = texelFetch(scFluids, ivec2(2, 0), 0);
            int slot = int(last.x + 0.5);
            if (camera.x > 0.5 || slot == 0) {
                return false;
            }
            AbzaLiquid liquid = abzaLiquid(slot);
            bool simulated = texelFetch(scFluids, ivec2(3, 0), 0).z > 0.5;
            lens = AbzaLensLiquid(last.y, last.z, liquid.tint, liquid.opacity, liquid.viscosity, liquid.heat, simulated);
            return liquid.drops;
        }
    #endif
    // Without the mod: water clear, lava molten, with the vanilla fluid types' thickness (1 and 6 times water's)
    if (abzaLensWater >= abzaLensLava && abzaLensWater > 1.0 / 64.0) {
        lens = AbzaLensLiquid(-2.0 * log2(abzaLensWater), 10.0, vec3(0.2, 0.35, 0.6), 0.3, 1.0, 300.0, false);
        return true;
    }
    if (abzaLensLava > 1.0 / 64.0) {
        lens = AbzaLensLiquid(-2.0 * log2(abzaLensLava), 10.0, vec3(0.9, 0.3, 0.05), 1.0, 6.0, 1300.0, false);
        return true;
    }
    return false;
}

// The drop over a point of the lens, from one layer of drops in cells cellSize (screen heights) high: the point on
// the drop's surface (x right, y up, 1 at its edge), the drop's radius (screen heights), how much it covers the point
// and how much it still glows
struct AbzaDrop {
    vec2 normal;
    float radius;
    float cover;
    float glow;
};

// A drop is found from its cell and the cells around: one cell to each side, three below where it started (it slides
// down) and one above (the tail it stretches upward). Radii stay under 0.58 cells and drops are gone before they have
// slid 2.4 cells, so no drop reaches past the cells looked at
AbzaDrop abzaDropLayer(vec2 p, float cellSize, AbzaLensLiquid lens, float seed, float density, float aspect) {
    AbzaDrop best = AbzaDrop(vec2(0.0), 0.0, 0.0, 0.0);
    vec2 q = p / cellSize;
    vec2 cell = floor(q);
    vec2 screenCells = vec2(aspect, 1.0) / cellSize;
    float thick = sqrt(max(lens.viscosity, 0.05));
    float sizeScale = clamp(0.85 + 0.2 * log2(thick * thick + 1.0), 0.6, 1.6);
    for (int dy = -1; dy <= 3; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            vec2 c = cell + vec2(dx, dy);
            if (any(lessThan(c, vec2(0.0))) || any(greaterThanEqual(c, screenCells))) {
                continue;
            }
            vec2 h = abzaCellHash(c + seed * 131.0);
            if (h.x > density) {
                continue;
            }
            vec2 h2 = abzaCellHash(c.yx + seed * 71.0 + 5.0);
            float life = (2.0 + 4.0 * h2.x) * thick;
            if (lens.seconds >= life) {
                continue;
            }
            float age = lens.seconds / life;
            float delay = (0.2 + 2.0 * h2.y) * thick;
            float speed = (0.3 + 2.4 * h.y * h.y) / (thick * thick);
            float moving = max(lens.seconds - delay, 0.0);
            float slide = speed * pow(moving, 1.4);
            // A sliding drop leaves water on its way: it shrinks and fades out over 2.4 cells
            float travel = slide / 2.4;
            if (travel >= 1.0) {
                continue;
            }
            float radius = (0.2 + 0.16 * h.y) * sizeScale * (1.0 - 0.35 * age) * (1.0 - 0.7 * travel * travel);
            vec2 centre = c + vec2(0.5 + 0.5 * (h2.x - 0.5), 0.5 + 0.5 * (h2.y - 0.5) - slide);
            vec2 d = q - centre;
            // Sliding drops stretch upward into a tail
            float stretch = 1.0 + min(speed * moving * 0.6, 1.0) * step(0.0, d.y);
            d.y /= stretch;
            float r2 = dot(d, d) / (radius * radius);
            if (r2 >= 1.3) {
                continue;
            }
            // Not quite round: a drop's edge wobbles a little around it
            float angle = atan(d.y, d.x);
            r2 *= 1.0 + 0.12 * sin(angle * 3.0 + 6.2831853 * h2.x) + 0.06 * sin(angle * 5.0 + 6.2831853 * h.y);
            if (r2 >= 1.0) {
                continue;
            }
            float cover = (1.0 - smoothstep(0.86, 1.0, r2)) * (1.0 - smoothstep(0.6, 1.0, age)) * (1.0 - smoothstep(0.55, 1.0, travel));
            float glow = exp(-lens.seconds / (1.2 * thick));
            // Molten drops flake off once they have cooled
            cover *= lens.heat >= 900.0 ? smoothstep(0.02, 0.2, glow) : 1.0;
            if (cover <= best.cover) {
                continue;
            }
            best.normal = d / radius;
            best.radius = radius * cellSize;
            best.cover = cover;
            best.glow = glow;
        }
    }
    return best;
}

#ifdef COMPANION_FLUIDS
    // The simulated drop or trail over a point, the highest surface where several overlap: the point's grid tile lists
    // its drops (entry = index + 1, texels (i, 5) and (i, 6)) and trails (entry = 257 + index, texels (i, 7 + i / 256)
    // and (i, 9 + i / 256)), ending at the first 0
    AbzaDrop abzaSimulatedDrop(vec2 coord, float aspect, float glow) {
        AbzaDrop best = AbzaDrop(vec2(0.0), 0.0, 0.0, glow);
        float bestHeight = 0.0;
        vec2 p = vec2(coord.x * aspect, coord.y);
        ivec2 tile = clamp(ivec2(coord * vec2(48.0, 27.0)), ivec2(0), ivec2(47, 26));
        int first = (tile.y * 48 + tile.x) * 4;
        bool done = false;
        for (int k = 0; k < 4 && !done; k++) {
            int g = first + k;
            vec4 entries = texelFetch(scFluids, ivec2(g % 256, 11 + g / 256), 0);
            for (int c = 0; c < 4; c++) {
                int entry = int(entries[c] + 0.5);
                if (entry == 0) {
                    done = true;
                    break;
                }
                vec2 normal;
                float radius;
                float cover;
                float height;
                if (entry <= 256) {
                    // A drop: (x, y, radius, seed) and (its way, stretch, cover). Stretched along its way with its area
                    // kept, the tail behind longer than the front, its edge wobbling a little
                    vec4 a = texelFetch(scFluids, ivec2(entry - 1, 5), 0);
                    vec4 b = texelFetch(scFluids, ivec2(entry - 1, 6), 0);
                    vec2 q = p - a.xy;
                    vec2 side = vec2(-b.y, b.x);
                    float along = dot(q, b.xy);
                    float ahead = a.z * sqrt(b.z);
                    vec2 n = vec2(along / (along >= 0.0 ? ahead : ahead * (1.0 + 0.6 * (b.z - 1.0))), dot(q, side) * sqrt(b.z) / a.z);
                    float r2 = dot(n, n);
                    if (r2 >= 1.3) {
                        continue;
                    }
                    float angle = atan(n.y, n.x);
                    r2 *= 1.0 + 0.12 * sin(angle * 3.0 + 6.2831853 * a.w) + 0.06 * sin(angle * 5.0 + 6.2831853 * fract(a.w * 7.3));
                    if (r2 >= 1.0) {
                        continue;
                    }
                    normal = b.xy * n.x + side * n.y;
                    radius = a.z;
                    cover = (1.0 - smoothstep(0.86, 1.0, r2)) * b.w;
                    height = sqrt(1.0 - r2) * a.z;
                }
                else {
                    // A trail: a thin film along a segment, (x0, y0, x1, y1) and (its half widths at each end, fade, seed)
                    int i = entry - 257;
                    vec4 a = texelFetch(scFluids, ivec2(i % 256, 7 + i / 256), 0);
                    vec4 b = texelFetch(scFluids, ivec2(i % 256, 9 + i / 256), 0);
                    vec2 way = a.zw - a.xy;
                    float t = clamp(dot(p - a.xy, way) / max(dot(way, way), 1e-10), 0.0, 1.0);
                    vec2 q = p - (a.xy + way * t);
                    float w = max(mix(b.x, b.y, t), 1e-5);
                    float r2 = dot(q, q) / (w * w);
                    if (r2 >= 1.0) {
                        continue;
                    }
                    normal = q / w * 0.8;
                    radius = w;
                    cover = (1.0 - smoothstep(0.4, 1.0, r2)) * b.z * 0.7;
                    height = sqrt(1.0 - r2) * w * 0.2;
                }
                if (height * cover > bestHeight) {
                    bestHeight = height * cover;
                    best.normal = normal;
                    best.radius = radius;
                    best.cover = cover;
                }
            }
        }
        return best;
    }
#endif

// The finished picture with drops on the lens
vec3 abzaLensDrops(vec3 color, vec2 coord) {
    AbzaLensLiquid lens;
    if (!abzaLensLiquid(lens) || lens.seconds < 0.0) {
        return color;
    }
    float aspect = screenSize.x / screenSize.y;
    vec2 p = vec2(coord.x * aspect, coord.y);
    AbzaDrop drop;
    #ifdef COMPANION_FLUIDS
        if (lens.simulated) {
            float glow = exp(-lens.seconds / (1.2 * sqrt(max(lens.viscosity, 0.05))));
            // Molten drops flake off as they cool: the mod takes them away by then
            drop = abzaSimulatedDrop(coord, aspect, glow);
        }
        else
    #endif
    {
        // A quick dip leaves fewer drops than a swim; bigger drops are fewer, so as much of the lens is covered
        float density = LENS_DROPS_AMOUNT * clamp(lens.stayed / 0.8, 0.3, 1.0) / (LENS_DROPS_SIZE * LENS_DROPS_SIZE);
        AbzaDrop large = abzaDropLayer(p, 0.11 * LENS_DROPS_SIZE, lens, 1.0, min(0.09 * density, 0.9), aspect);
        AbzaDrop small = abzaDropLayer(p, 0.045 * LENS_DROPS_SIZE, lens, 2.0, min(0.04 * density, 0.9), aspect);
        drop = large.cover >= small.cover ? large : small;
    }
    if (drop.cover <= 0.0) {
        return color;
    }
    // The drop's surface: a cap of a sphere, steepest at its edge
    vec2 n = drop.normal;
    float n2 = min(dot(n, n), 0.999);
    vec3 normal = normalize(vec3(n * 1.3, sqrt(1.0 - n2)));
    // A drop is a small lens: it shows a smaller, upside-down picture of what is around it
    vec2 bend = -n * (0.9 + 1.2 * n2) * drop.radius * 3.0;
    vec3 seen = textureLod(colortex0, clamp(coord + bend * vec2(1.0 / aspect, 1.0), 0.0, 1.0), 0.0).rgb;
    // How bright the light above is, from the top of the picture: keeps highlights faint in the dark
    vec3 above = max(max(textureLod(colortex0, vec2(0.2, 0.92), 0.0).rgb, textureLod(colortex0, vec2(0.5, 0.97), 0.0).rgb),
                     textureLod(colortex0, vec2(0.8, 0.92), 0.0).rgb);
    float light = clamp(dot(above, vec3(0.3, 0.6, 0.1)) * 1.3, 0.12, 1.0);
    vec3 tint = pow(clamp(lens.tint, 0.0, 1.0), vec3(1.0 / 2.2));
    vec3 hue = tint / max(max(tint.r, tint.g), max(tint.b, 1e-3));
    // Clear liquids barely tint what is seen through them; opaque ones show their own colour, shaded by the light
    // through them
    vec3 body = seen * mix(vec3(1.0), hue, clamp(lens.opacity * lens.opacity * lens.opacity * 0.2, 0.0, 1.0)) * 1.06;
    body = mix(body, tint * (0.3 + 0.7 * dot(seen, vec3(0.3, 0.6, 0.1))) * (0.7 + 0.3 * normal.z), smoothstep(0.9, 1.0, lens.opacity));
    if (lens.heat >= 900.0) {
        // Molten drops cool from their glow to a dark crust
        vec3 glow = abzaBlackbody(lens.heat * mix(0.5, 0.85, drop.glow));
        body = mix(vec3(0.04, 0.035, 0.03), pow(glow, vec3(1.0 / 2.2)), drop.glow);
    }
    // A thin dark edge where the drop's side bends the light away, and the light it gathers at its lower side
    body *= 1.0 - 0.45 * smoothstep(0.72, 0.98, n2);
    float gathered = smoothstep(0.4, 0.8, n2) * (1.0 - smoothstep(0.82, 0.97, n2)) * clamp(-n.y * 1.6 - 0.3, 0.0, 1.0);
    body += gathered * 0.3 * light * (1.0 - lens.opacity * 0.7);
    // Gloss: a sharp highlight of the light above and a soft sheen around it
    const vec3 halfway = normalize(normalize(vec3(-0.45, 0.7, 0.55)) + vec3(0.0, 0.0, 1.0));
    float facing = max(dot(normal, halfway), 0.0);
    body += (pow(facing, 160.0) * 1.1 + pow(facing, 16.0) * 0.1) * light;
    return mix(color, body, drop.cover);
}

#endif
