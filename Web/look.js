// What Killer Gorilla looks like: its own Metal shaders (Shaders.swift), translated. BBCGameKit/Web/page/render.js has the rest.
export const bloom = { threshold: 1.22, knee: 0.35, gain: 0.68 };

export const backdrop = `void main() {
  vec2 w = vec2(cam.x + (uv.x - 0.5) * cam.z, cam.y + (0.5 - uv.y) * cam.w), arena = level.xy;
  float t = params.x;
  colour = vec4(0.0, 0.0, 0.0, 1.0);
  // Black outside the field, and everywhere in the BBC Micro picture.
  if (params.y > 0.5 || max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y)) > 0.0) return;
  float stage = floor(level.z + 0.5), sy = w.y / arena.y;
  bool foundry = stage == 1.0;
  float kx = arena.x / 720.0;         // the decorations were placed for a field 720 wide

  // Sky and drifting haze.
  vec3 col = mix(skyBottom.rgb, skyTop.rgb, pow(clamp(sy, 0.0, 1.0), 0.72));
  col += skyBottom.rgb * fbm(w * 0.004 + vec2(t * 0.015, -t * 0.008)) * 0.45;

  // Two searchlights.
  for (int b = 0; b < 2; b++) {
    float angle = (b == 0 ? 0.28 : -0.32) + sin(t * (b == 0 ? 0.45 : 0.37) + float(b) * 2.0) * 0.24;
    vec2 rel = w - vec2((b == 0 ? 190.0 : 540.0) * kx, 30.0);
    if (rel.y > 0.0) {
      float beam = mstep(28.0 + rel.y * 0.09, 0.0, abs(rel.x - rel.y * sin(angle))) * mstep(760.0, 120.0, rel.y);
      col += skyTop.rgb * beam * (foundry ? 0.16 : 0.26);
    }
  }

  if (!foundry && sy > 0.35) {        // stars
    vec2 cell = floor(w / 18.0);
    float h = hash21(cell + 7.3);
    if (h < 0.018) {
      vec2 at = vec2(hash21(cell + 1.1), hash21(cell + 5.7)) * 0.7 + 0.15;
      float tw = 0.55 + 0.45 * sin(t * (2.0 + h * 25.0) + h * 40.0);
      col += vec3(0.85, 0.92, 1.0) * mstep(0.11, 0.0, length(fract(w / 18.0) - at)) * tw * smoothstep(0.35, 0.75, sy) * 0.65;
    }
  }

  if (foundry) {                      // the glow of the pit, steel columns and cross-trusses
    col += rockC.rgb * exp(-max(0.0, w.y) / 170.0) * (0.85 + 0.15 * sin(t * 5.0 + w.x * 0.02)) * 0.42;
    float cx = abs(fract(w.x / 120.0 + 0.5) - 0.5) * 120.0;
    if (cx < 14.0) {
      col = mix(col, rockA.rgb * 0.75, mstep(14.0, 9.0, cx) * 0.75);
      col += rockB.rgb * (mstep(14.0, 11.0, cx) - mstep(10.0, 7.0, cx)) * 0.2;
    }
    if (abs(fract(w.y / 145.0) - 0.5) * 145.0 < 6.0) col = mix(col, rockA.rgb * 0.6, 0.55);
  } else {
    for (int band = 0; band < 2; band++) {      // two rows of skyscrapers with lit windows
      bool back = band == 0;
      float bw = back ? 48.0 : 62.0, bx = w.x + float(band) * 23.0, n = floor(bx / bw);
      float top = (back ? 250.0 : 165.0) + hash21(vec2(n + float(band) * 41.0, stage * 7.0 + 3.0)) * (back ? 270.0 : 210.0);
      if (w.y < top && w.y >= 0.0) {
        col = mix(col, rockA.rgb * (back ? 0.42 : 0.62), back ? 0.75 : 0.88);
        float lx = fract(bx / bw) * bw, wy = fract(w.y / 14.0), wx = fract(lx / 9.5);
        if (lx > 6.0 && lx < bw - 6.0 && wy > 0.25 && wy < 0.72 && wx > 0.22 && wx < 0.78) {
          float h = hash21(vec2(floor(lx / 9.5) + n * 8.0, floor(w.y / 14.0)) + stage * 13.0);
          if (h > 0.68) col += mix(rockC.rgb, vec3(0.75, 0.9, 1.0), step(0.89, h)) * (back ? 0.14 : 0.24);
        }
      }
      if (!back && top > 325.0) {               // a mast and beacon on the tall ones
        vec2 mast = vec2((n + 0.5) * bw - 23.0, top + 16.0);
        if (abs(w.x - mast.x) < 1.3 && w.y > top && w.y < mast.y) col = mix(col, rockB.rgb, 0.7);
        col += vec3(1.0, 0.22, 0.15) * exp(-length(w - mast) * 0.22) * pow(max(0.0, sin(t * 2.6 + n * 1.9)), 6.0) * 1.1;
      }
    }
    float dx = abs(w.x - 565.0 * kx), dy = abs(w.y - 636.0);      // a crane
    if (dx < 11.0 && w.y > 40.0 && w.y < 645.0) {
      float lattice = step(0.84, fract((w.x + w.y) * 0.08)) + step(0.84, fract((w.x - w.y) * 0.08));
      col = mix(col, rockA.rgb * 0.45, clamp(lattice + step(8.5, dx), 0.0, 1.0) * 0.65);
    }
    if (w.x > 395.0 * kx && w.x < 680.0 * kx && dy < 9.0)
      col = mix(col, rockA.rgb * 0.45, clamp(step(0.82, fract((w.x + w.y) * 0.09)) + step(6.8, dy), 0.0, 1.0) * 0.65);
  }

  // Rising sparks.
  vec2 sp = vec2(w.x + sin(t * 0.7 + w.y * 0.015) * 14.0, w.y - t * (foundry ? 28.0 : 16.0)) / 26.0, cell = floor(sp);
  float h = hash21(cell + 31.7);
  if (h < (foundry ? 0.032 : 0.016)) {
    vec2 at = vec2(hash21(cell + 4.0), hash21(cell + 9.0)) * 0.8 + 0.1;
    float tw = 0.4 + 0.6 * sin(t * (3.0 + h * 15.0) + h * 25.0);
    col += rockC.rgb * mstep(0.11, 0.0, length(fract(sp) - at)) * tw * 1.45;
  }

  // Light from the oil drum, the hero, fireballs and explosions.
  vec3 lit = vec3(0.0);
  for (int i = 0; i < 6; i++) {
    vec4 lp = lightPos(i);
    if (lp.w <= 0.0) continue;
    float dist = length(lp.xy - w);
    if (dist > lp.z) continue;
    float att = 1.0 - dist / lp.z;
    lit += lightCol(i).rgb * lp.w * att * att;
  }
  col += col * lit * 2.0 + lit * 0.06;

  // A red pulse along the bottom when the bonus is nearly gone.
  colour.rgb = col + vec3(0.8, 0.08, 0.06) * mstep(140.0, 0.0, w.y) * level.w * (0.5 + 0.5 * sin(t * 9.0)) * 0.16;
}`;

export const composite = `void main() {
  if (int(a.x + 0.5) == 2) {          // BBC Micro: a little glow and tone mapping, and nothing else
    colour = vec4(aces((drawn(scene, uv).rgb + drawn(bloom, uv).rgb * a.y + flash.rgb) * 1.06) * a.w, 1.0);
    return;
  }
  vec2 dir = uv - 0.5;
  float ca = 0.0005 * dot(dir, dir) * 4.0;
  vec3 col = vec3(drawn(scene, uv - dir * ca).r, drawn(scene, uv).g, drawn(scene, uv + dir * ca).b);
  col += drawn(bloom, uv).rgb * a.y + flash.rgb;
  col = aces(col * 1.05);
  col *= 1.0 - dot(dir, dir) * 0.55;
  col += (hash21(gl_FragCoord.xy + fract(a.z) * 91.0) - 0.5) * 0.016;
  colour = vec4(col * a.w, 1.0);
}`;
