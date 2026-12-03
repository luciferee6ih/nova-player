// NOVA liquid glass lens (iOS 26 style refraction).
//
// The bevel bend, the chromatic split and the rim light are ported from
// glisse (https://github.com/0kzh/glisse, MIT, Copyright (c) 2026 Kelvin
// Zhang); see NOTICE. Simplified for phones: circular corners, three
// colour readings instead of seven, no extra layers.
//
// 1.5: interior fast path (no refraction work deeper than the bevel), a
// dome term that tilts the bevel normal toward the centre, softer normals
// round the corners and a two-sided rim highlight (ideas from the owner's
// AndroidLiquidGlass backdrop library, written here for GLSL / Impeller).
//
// Used as a BackdropFilter image filter (Impeller only). The engine sets
// uSize to the size of the bound backdrop texture and uTexture to it.
// uRect is the glass in that texture's pixels.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec4 uRect;      // left, top, width, height (texture pixels)
uniform float uRadius;   // corner radius (pixels)
uniform float uDepth;    // bevel width (pixels)
uniform float uBend;     // how far the rim pulls the picture in (pixels)
uniform float uSplit;    // chromatic split, share of the bend
uniform float uSaturation;
uniform vec4 uTint;      // straight rgb + strength
uniform vec2 uLight;     // rim light strength, rim light width (pixels)
uniform sampler2D uTexture;

out vec4 fragColor;

vec4 under(vec2 px) {
  vec2 uv = clamp(px / uSize, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uTexture, uv);
}

float roundBox(vec2 p, vec2 halfSize, float r) {
  vec2 q = abs(p) - halfSize + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 halfSize = uRect.zw * 0.5;
  vec2 from = p - (uRect.xy + halfSize);
  float r = min(uRadius, min(halfSize.x, halfSize.y));
  float edge = roundBox(from, halfSize, r);
  if (edge > 1.0) {
    fragColor = under(p);
    return;
  }

  // Deeper inside than the bevel: nothing bends; only saturation and tint.
  float x = clamp(-edge / max(uDepth, 0.001), 0.0, 1.0);
  if (x >= 1.0) {
    vec4 c0 = under(p);
    float g0 = dot(c0.rgb, vec3(0.2126, 0.7152, 0.0722));
    c0.rgb = clamp(mix(vec3(g0), c0.rgb, uSaturation), 0.0, c0.a);
    float t0 = clamp(uTint.a * mix(0.8, 1.45, g0), 0.0, 0.92);
    fragColor = c0 * (1.0 - t0) + vec4(uTint.rgb * t0, t0);
    return;
  }

  // The way out through the nearest rim, turned smoothly round the corners
  // (normals from a 1.5x larger corner, so they swing gradually), tilted a
  // little toward the centre so the bevel reads as a dome.
  float rn = min(r * 1.5, min(halfSize.x, halfSize.y));
  vec2 q = abs(from) - halfSize + rn;
  vec2 outward = (q.x > 0.0 && q.y > 0.0)
    ? sign(from) * normalize(q)
    : (q.x > q.y ? vec2(sign(from.x), 0.0) : vec2(0.0, sign(from.y)));
  float lenFrom = length(from);
  if (lenFrom > 0.001) {
    outward = normalize(outward + 0.15 * from / lenFrom);
  }

  // A point x of the bevel in from the rim shows what is
  // bend * (1 - sqrt((2 - x) * x)) further in (glisse / Apple's profile).
  float pull = uBend * (1.0 - sqrt((2.0 - x) * x));
  vec2 base = p - outward * pull;
  vec2 spread = outward * pull * uSplit;

  vec4 c;
  if (dot(spread, spread) < 0.04) {
    c = under(base);
  } else {
    vec4 a = under(base + spread);
    vec4 b = under(base);
    vec4 d = under(base - spread);
    c = vec4(a.r, b.g, d.b, (a.a + b.a + d.a) / 3.0);
  }

  float grey = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
  c.rgb = clamp(mix(vec3(grey), c.rgb, uSaturation), 0.0, c.a);

  // Adaptive tint: a brighter backdrop gets a little more tint so what is
  // on the glass stays readable; a dark one stays clear.
  float ta = clamp(uTint.a * mix(0.8, 1.45, grey), 0.0, 0.92);
  c = c * (1.0 - ta) + vec4(uTint.rgb * ta, ta);

  // Rim light: a fine line along the edge, brightest facing the key light
  // from the upper left, weaker for its echo from the lower right.
  if (uLight.x > 0.0) {
    float line = clamp(1.0 + edge / max(uLight.y, 0.5), 0.0, 1.0);
    // Two-sided: |n . light| raised to a falloff lights the key edge and
    // its opposite, darker sides stay faint.
    float facing = dot(outward, vec2(-0.7071, -0.7071));
    float key = pow(clamp(facing, 0.0, 1.0), 1.5);
    float fill = pow(clamp(-facing, 0.0, 1.0), 1.5);
    float lit = uLight.x * (0.25 + 0.75 * max(key, 0.6 * fill)) * line * line;
    c = c * (1.0 - lit) + vec4(lit);
  }
  fragColor = c;
}
