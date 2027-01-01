//
//  ABZA Shader: the beams of flashlights on rain and snow. gbuffers_weather has one number for the light on a drop or a flake,
//  0.5 in the shade to 1 in the sun. It goes through colortex0's 8 bits on the way to Composite5, which leaves it 51 steps
//  (Weather.frag puts it on 0.4 of the range). While a beam shines it holds both lights, the sun's in 5 steps and the beams' in 10
//

#ifndef ABZA_BEAM_RAIN_GLSL
#define ABZA_BEAM_RAIN_GLSL

#ifdef ABZA_LAMPS_SUN

bool abzaBeamsShine() {
    int rows = abzaLampCount() * 5;
    for (int row = 5; row <= rows; row += 5) {
        if (abzaIsBeam(row)) {
            return true;
        }
    }
    return false;
}

// sun: 0 to 1; pos: the drop's, relative to the camera
float abzaPackRainLight(float sun, vec3 pos) {
    float beams = 0.0;
    int rows = abzaLampCount() * 5;
    for (int row = 5; row <= rows; row += 5) {
        AbzaLampHere here = abzaLampAt(row, pos);
        float light = max(here.light.r, max(here.light.g, here.light.b));
        if (abzaIsBeam(row) && light > 1e-4) {
            abzaBeamStart(row, here.toLamp);
            beams += light * dot(abzaBeamAirLight(pos), vec3(1.0 / 3.0));
        }
    }
    return 0.5 + (round(clamp(sun, 0.0, 1.0) * 4.0) * 10.0 + round(sqrt(clamp(beams, 0.0, 1.0)) * 9.0)) / 102.0;
}

// The two lights of a packed number: the sun's (0 to 1), and the beams' in their colour
float abzaUnpackRainLight(float lit, out vec3 beams) {
    float steps = clamp(round((lit - 0.5) * 102.0), 0.0, 49.0);
    float sun = floor(steps / 10.0 + 0.01);
    vec3 color = vec3(0.0);
    int rows = abzaLampCount() * 5;
    for (int row = 5; row <= rows; row += 5) {
        color += abzaIsBeam(row) ? abzaLampsInfo[row + 2].rgb : vec3(0.0);
    }
    beams = color * (pow2((steps - sun * 10.0) / 9.0) / max(max(color.r, max(color.g, color.b)), 1e-5));
    return sun / 4.0;
}

#endif
#endif
