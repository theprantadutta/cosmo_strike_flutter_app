#version 460 core
#include <flutter/runtime_effect.glsl>

// The whole playfield, drawn small, shown as an old phone's LCD: one texel is
// one dot, four shades of ink on a lit panel, one accent colour.
precision highp float;

uniform vec2 uSize;    // playfield, logical px
uniform vec2 uCells;   // dots across / down
uniform vec3 uGlow;    // panel, lit middle
uniform vec3 uPaper;   // panel, towards the edges
uniform vec3 uLight;   // faint ink
uniform vec3 uDim;     // half ink
uniform vec3 uInk;     // full ink
uniform vec3 uHot;     // accent
uniform float uLine;   // hairline between dots, part of a dot
uniform sampler2D uScene;

out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy / uSize;
  vec2 c = p * uCells;
  vec3 s = texture(uScene, (floor(c) + 0.5) / uCells).rgb;

  float hi = max(s.r, max(s.g, s.b));
  float level = 0.5 * hi + 0.5 * dot(s, vec3(0.299, 0.587, 0.114));

  vec2 d = (p - vec2(0.5, 0.46)) * vec2(1.0, 0.9);
  vec3 panel = mix(uGlow, uPaper, smoothstep(0.05, 0.62, length(d)));

  vec3 ink = panel;
  // Scenery gets a tone of its own, half as strong as the faintest object.
  ink = mix(ink, mix(panel, uLight, 0.5), step(0.17, level));
  ink = mix(ink, uLight, step(0.285, level));
  ink = mix(ink, uDim, step(0.45, level));
  ink = mix(ink, uInk, step(0.72, level));
  ink = mix(ink, uHot, step(0.30, s.r - s.b) * step(0.30, level));

  // The hairline between dots.
  vec2 f = fract(c);
  float line = max(step(f.x, uLine), step(f.y, uLine));
  float lit = step(0.17, level);
  vec3 color = mix(ink, mix(panel, uDim, 0.07), line * mix(1.0, 0.42, lit));
  fragColor = vec4(color, 1.0);
}
