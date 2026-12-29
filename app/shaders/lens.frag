// Bends what is behind a pane of glass near its rim, the way a thick, rounded
// piece of glass does. Runs as a backdrop filter, after the blur.
#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uTexture;   // Size of the backdrop. Set by the engine.
uniform vec4 uPane;      // Left, top, width and height of the glass.
uniform float uRadius;
uniform float uRim;      // How far in from the edge the glass is curved.
uniform float uBend;     // How far light is moved at the very edge.
uniform float uShine;    // How bright the rim lights up.
uniform sampler2D uBackdrop;

out vec4 fragColor;

// Distance to the edge of a rounded rectangle, negative inside.
float edgeDistance(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + radius;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

vec4 backdrop(vec2 at) {
  vec2 uv = clamp(at / uTexture, 0.001, 0.999);
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBackdrop, uv);
}

void main() {
  vec2 at = FlutterFragCoord().xy;
  vec2 halfSize = uPane.zw * 0.5;
  vec2 p = at - uPane.xy - halfSize;
  float radius = min(uRadius, min(halfSize.x, halfSize.y));
  float d = edgeDistance(p, halfSize, radius);

  // 0 on the flat part of the glass, 1 at its edge. While a page slides, the
  // glass is briefly not where it was painted: then it is simply flat.
  float t = d > 0.0 ? 0.0 : clamp(1.0 + d / uRim, 0.0, 1.0);
  if (t == 0.0) {
    fragColor = backdrop(at);
    return;
  }

  vec2 e = vec2(1.0, 0.0);
  vec2 slope = vec2(
    edgeDistance(p + e.xy, halfSize, radius) - edgeDistance(p - e.xy, halfSize, radius),
    edgeDistance(p + e.yx, halfSize, radius) - edgeDistance(p - e.yx, halfSize, radius));
  vec2 normal = slope / max(length(slope), 0.0001);

  // The surface curves like a quarter circle.
  float bend = uBend * (1.0 - sqrt(1.0 - t * t));
  // Blue bends a little more than red, which gives a faint coloured fringe.
  float r = backdrop(at - normal * bend * 0.92).r;
  vec4 g = backdrop(at - normal * bend);
  float b = backdrop(at - normal * bend * 1.08).b;
  vec3 colour = vec3(r, g.g, b);

  // Light from the upper left catches the rim there and, weaker, opposite.
  float facing = dot(normal, normalize(vec2(-0.6, -0.8)));
  float shine = uShine * pow(t, 5.0) * (0.34 * max(facing, 0.0) + 0.14 * max(-facing, 0.0));
  fragColor = vec4(min(colour + shine, 1.0), g.a);
}
