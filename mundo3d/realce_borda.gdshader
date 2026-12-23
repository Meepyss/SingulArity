shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
// Contorno de espessura fixa na tela: cópias da peça deslocadas alguns pixels em
// volta dela (o ângulo vem em INSTANCE_CUSTOM.x), menos onde o miolo já marcou.
stencil_mode read, compare_not_equal, 1;

uniform vec4 cor : source_color = vec4(1.0);
uniform float grossura = 3.0;  // pixels numa tela de 900 de altura

void vertex() {
	float a = INSTANCE_CUSTOM.x;
	vec4 p = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	p.xy += vec2(cos(a), sin(a)) * grossura * (VIEWPORT_SIZE.y / 900.0) * 2.0 / VIEWPORT_SIZE * p.w;
	POSITION = p;
}

void fragment() {
	ALBEDO = cor.rgb;
	ALPHA = cor.a;
}
