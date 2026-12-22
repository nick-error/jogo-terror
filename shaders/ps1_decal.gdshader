shader_type spatial;
// Mancha colada numa superfície (sangue, sujeira, teia): mistura por alpha e um empurrão
// na direção da câmera, para nunca "brigar" (piscar) com o piso/parede de baixo.
render_mode blend_mix, depth_draw_never, diffuse_lambert, specular_disabled, cull_disabled;
#define DECAL
#include "res://shaders/ps1_world.gdshaderinc"
