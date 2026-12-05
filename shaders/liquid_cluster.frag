// NOVA liquid glass for the bottom cluster (1.1.2): the tab bar capsule,
// the round Search / back buttons and the mini player, all in one
// backdrop pass. Each piece is a rounded-rect lens (signed distance): the
// picture behind is magnified a little inside, bent inward along the rim
// with a slight chromatic split, tinted with the cover's colour and lit by
// a specular rim. Written for Impeller (used as a BackdropFilter image
// filter); the engine sets uSize and uTexture.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec4 uRectA;   // left, top, width, height (texture pixels); w = 0: unused
uniform vec4 uRectB;
uniform vec4 uRectC;
uniform vec3 uRadii;   // corner radius of A, B, C (pixels)
uniform float uZoom;   // magnification inside (1 = none)
uniform float uDepth;  // bevel width (pixels)
uniform float uBend;   // how far the rim pulls the picture in (pixels)
uniform float uSplit;  // chromatic split, share of the bend
uniform vec4 uTint;    // straight rgb + strength
uniform vec2 uLight;   // rim strength, rim width (pixels)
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

// Distance to piece [rect] (negative inside); [from] gets the point
// relative to its centre, [halfSize] and [r] its half size and radius.
float pieceEdge(vec2 p, vec4 rect, float radius, out vec2 from,
                out vec2 halfSize, out float r) {
  halfSize = rect.zw * 0.5;
  from = p - (rect.xy + halfSize);
  r = min(radius, min(halfSize.x, halfSize.y));
  if (rect.z <= 0.5 || rect.w <= 0.5) return 1.0e5;
  return roundBox(from, halfSize, r);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 from; vec2 halfSize; float r;
  vec2 fB; vec2 hB; float rB;
  vec2 fC; vec2 hC; float rC;
  float edge = pieceEdge(p, uRectA, uRadii.x, from, halfSize, r);
  float eB = pieceEdge(p, uRectB, uRadii.y, fB, hB, rB);
  float eC = pieceEdge(p, uRectC, uRadii.z, fC, hC, rC);
  if (eB < edge) { edge = eB; from = fB; halfSize = hB; r = rB; }
  if (eC < edge) { edge = eC; from = fC; halfSize = hC; r = rC; }
  if (edge > 1.0) {
    fragColor = under(p);
    return;
  }
  vec2 centre = p - from;

  // Magnified inside: the picture is read nearer the centre.
  vec2 base = centre + from / max(uZoom, 0.01);

  // Along the rim the picture is pulled in further (a convex bevel), with
  // the three colours pulled by slightly different amounts.
  float x = clamp(-edge / max(uDepth, 0.001), 0.0, 1.0);
  vec2 q = abs(from) - halfSize + r;
  vec2 outward = (q.x > 0.0 && q.y > 0.0)
    ? sign(from) * normalize(q)
    : (q.x > q.y ? vec2(sign(from.x), 0.0) : vec2(0.0, sign(from.y)));
  float pull = uBend * (1.0 - sqrt((2.0 - x) * x));
  base -= outward * pull;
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

  // Cover-coloured tint, a little stronger over bright content so what
  // sits on the glass stays readable.
  float grey = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
  float ta = clamp(uTint.a * mix(0.8, 1.45, grey), 0.0, 0.92);
  c = c * (1.0 - ta) + vec4(uTint.rgb * ta, ta);

  // Specular rim: bright toward the key light (upper left), a softer echo
  // on the opposite side.
  if (uLight.x > 0.0) {
    float line = clamp(1.0 + edge / max(uLight.y, 0.5), 0.0, 1.0);
    float facing = dot(outward, vec2(-0.7071, -0.7071));
    float key = pow(clamp(facing, 0.0, 1.0), 1.5);
    float fill = pow(clamp(-facing, 0.0, 1.0), 1.5);
    float lit = uLight.x * (0.25 + 0.75 * max(key, 0.6 * fill)) * line * line;
    c = c * (1.0 - lit) + vec4(lit);
  }
  // Soft anti-aliased outer edge.
  float inside = clamp(0.5 - edge, 0.0, 1.0);
  fragColor = mix(under(p), c, inside);
}
