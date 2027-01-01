#version 330 compatibility

#if defined IS_IRIS && MC_VERSION >= 12109
const float shadowDistanceRenderMul = 1.0;
const bool shadowHardwareFiltering0 = true;
#else
// (one chunk from "Shadow distance" 16 on: at 0 chunks Oculus leaves the shadow step out, and with it flashlights' beams)
const float shadowDistanceRenderMul = 0.063;
#endif

#include "/programs/composite/Composite13.frag"
