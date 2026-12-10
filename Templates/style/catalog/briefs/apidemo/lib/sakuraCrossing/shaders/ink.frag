#version 460 core

// Screen-space ink from the second difference of linear depth (port of the
// source's INK_SHADER). A first difference smears ink across grazing
// surfaces; the second difference is flat across any plane, so it fires only
// on silhouettes and creases. Convex edges ink strongly, concave faintly.
// Runs before tone mapping on the linear HDR scene color.

precision highp float;

uniform sampler2D input_color;
uniform sampler2D input_depth;

// resolution: (w, h, 1/w, 1/h). frame: (time, -, -, -).
uniform PostFrameInfo {
  vec4 resolution;
  vec4 frame;
}
post_frame;

// params0: (thickness, sens, concave, concave_amount)
// params1: (fade_start, fade_end, strength, sky_depth)
// ink_color: rgb = linear ink color
uniform InkInfo {
  vec4 params0;
  vec4 params1;
  vec4 ink_color;
}
ink;

uniform GradeInfo {
  vec4 shadow_tint;
  vec4 light_tint;
  vec4 params0;
}
grade;

in vec2 v_uv;

out vec4 frag_color;

float LinearDepth(vec2 uv) {
  return texture(input_depth, uv).r;
}

void main() {
  vec3 col = texture(input_color, v_uv).rgb;

  vec2 texel = post_frame.resolution.zw;
  vec2 t = texel * ink.params0.x;
  float dc = LinearDepth(v_uv);

  if (dc <= ink.params1.w && ink.params1.z > 0.0) {
    float dl = LinearDepth(v_uv - vec2(t.x, 0.0));
    float dr = LinearDepth(v_uv + vec2(t.x, 0.0));
    float du = LinearDepth(v_uv + vec2(0.0, t.y));
    float dd = LinearDepth(v_uv - vec2(0.0, t.y));

    float sx = (dl + dr - 2.0 * dc) / dc;
    float sy = (du + dd - 2.0 * dc) / dc;
    float convex = max(0.0, sx) + max(0.0, sy);
    float concave = max(0.0, -sx) + max(0.0, -sy);
    float sens = ink.params0.y;
    float edge = smoothstep(sens * 0.32, sens, convex);
    edge = max(edge,
               smoothstep(ink.params0.z, ink.params0.z * 3.4, concave) *
                   ink.params0.w);
    edge *= 1.0 - smoothstep(ink.params1.x, ink.params1.y, dc);
    edge *= ink.params1.z;
    vec3 line = mix(ink.ink_color.rgb, col * 0.42, 0.22);
    col = mix(col, line, clamp(edge, 0.0, 1.0));
  }

  float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
  float k = smoothstep(0.02, 0.55, l);
  col *= mix(grade.shadow_tint.rgb, grade.light_tint.rgb, k);
  float warmth = grade.params0.w;
  col += vec3(warmth, warmth * 0.45, 0.0) * l * 0.35;
  col += grade.params0.y * (1.0 - k);
  col = mix(vec3(l), col, grade.params0.x);
  float r = length(v_uv - 0.5) * 1.42;
  col *= 1.0 - grade.params0.z * pow(clamp(r, 0.0, 1.0), 2.6);
  frag_color = vec4(max(col, vec3(0.0)), 1.0);
}
