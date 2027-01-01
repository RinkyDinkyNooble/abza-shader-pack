#version 330 compatibility

// (one chunk from "Shadow distance" 16 on: at 0 chunks Oculus leaves the shadow step out, and with it flashlights' beams)
const float shadowDistanceRenderMul = 0.063;

#include "/programs/composite/Composite13.frag"
