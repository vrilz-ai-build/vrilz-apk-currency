// Buram bertahap: paling kuat di atas, memudar mulus sampai nol.
#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;     // diisi otomatis oleh Flutter
uniform float u_tinggi;  // tinggi area buram (pixel)
uniform float u_radius;  // radius buram terbesar (pixel)
uniform vec2 u_arah;     // (1,0) mendatar, (0,1) tegak
uniform float u_balik;   // 1 = paling kuat di bawah, 0 = di atas
uniform sampler2D u_texture;

out vec4 fragColor;

vec4 ambil(vec2 uv) {
#if defined(IMPELLER_TARGET_OPENGLES) && !defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
  uv.y = 1.0 - uv.y;
#endif
  return texture(u_texture, uv);
}

void main() {
  vec2 titik = FlutterFragCoord().xy;
  float y = u_balik > 0.5 ? u_size.y - titik.y : titik.y;
  float radius = u_radius * smoothstep(0.0, 1.0, 1.0 - y / u_tinggi);
  vec4 jumlah = vec4(0.0);
  float total = 0.0;
  for (int i = -12; i <= 12; i++) {
    float x = float(i) / 12.0;
    float bobot = exp(-3.0 * x * x);
    jumlah += ambil((titik + u_arah * x * radius) / u_size) * bobot;
    total += bobot;
  }
  fragColor = jumlah / total;
}
