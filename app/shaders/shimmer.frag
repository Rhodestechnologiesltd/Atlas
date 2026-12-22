// Diagonal violet -> cyan light sweep shown while AI is analyzing.
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;     // widget size in logical px
uniform float uTime;    // seconds
uniform vec4 uColorA;   // violet, premultiplied rgba
uniform vec4 uColorB;   // cyan, premultiplied rgba

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  // Band travels along the diagonal every 1.4 s.
  float t = fract(uTime / 1.4);
  float d = (uv.x + uv.y) * 0.5;               // 0..1 along the diagonal
  float center = mix(-0.3, 1.3, t);
  float band = exp(-pow((d - center) * 6.0, 2.0)); // soft gaussian band
  vec4 tint = mix(uColorA, uColorB, uv.x);
  // Faint scanlines for a "high-tech" texture.
  float scan = 0.04 * sin(FlutterFragCoord().y * 1.6);
  fragColor = tint * (band * 0.55 + 0.08 + scan);
}
