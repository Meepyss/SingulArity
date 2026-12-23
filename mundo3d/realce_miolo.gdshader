shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
// Silhueta do objeto em destaque. Marca o estêncil, para o contorno sair só por
// fora, e cobre a peça com um tom. Cada ponto da tela é pintado uma vez só.
stencil_mode read, write, compare_not_equal, 1;

uniform vec4 tom : source_color = vec4(1.0, 1.0, 1.0, 0.0);

void fragment() {
	ALBEDO = tom.rgb;
	ALPHA = tom.a;
}
