shader_type spatial;
render_mode specular_disabled;
// Material único de todas as peças 3D. A cor vem da paleta (paleta.png, gerada
// por arte/blender/pecas.py): cada face da malha aponta para um quadradinho.
//
// INSTANCE_CUSTOM troca o que muda de uma instância para outra:
//   x = roupa (0 pesquisa, 1 treino, 2 produto, 3 sem equipe, 4 a 7 fundador)
//   y = tom de pele (0 a 3)   z = cabelo (0 a 3; 4 a 7 só do fundador)
//   w = estado das luzes (0 apagado, 1 ligado, 2 com falha)

uniform sampler2D paleta : source_color, filter_nearest;
// Cores que o jogador escolhe para o lab (ver Pecas.pintar).
uniform vec3 marca : source_color = vec3(0.91, 0.59, 0.05);
uniform vec3 parede : source_color = vec3(0.90, 0.88, 0.82);

varying flat vec4 escolha;

void vertex() {
	escolha = INSTANCE_CUSTOM;
}

vec3 cor(int coluna, int linha) {
	return texelFetch(paleta, ivec2(coluna, linha), 0).rgb;
}

void fragment() {
	ivec2 q = ivec2(UV * vec2(textureSize(paleta, 0)));
	bool luz = q.y == 5 || (q.y == 7 && (q.x == 2 || q.x == 3));
	if (q.y == 2) {
		int estado = int(escolha.w + 0.5);
		if (q.x == 0) {
			int roupa = int(escolha.x + 0.5);
			q = ivec2(roupa, roupa < 4 ? 3 : 6);
		} else if (q.x == 1) {
			q = ivec2(4 + int(escolha.y + 0.5), 3);
		} else if (q.x == 2) {
			int cabelo = int(escolha.z + 0.5);
			q = ivec2(cabelo, cabelo < 4 ? 4 : 5);
		} else if (q.x == 3 || q.x == 4) {
			luz = true;
			q = ivec2(estado == 0 ? 7 : (estado == 2 ? 6 : q.x + 1), 4);
		}
	}
	vec3 c = cor(q.x, q.y);
	if (q.y == 7) {
		if (q.x == 0) {
			c = marca;
		} else if (q.x == 7) {
			c = mix(marca, vec3(1.0), 0.3);
		} else if (q.x == 1) {
			c = parede;
		}
	}
	// Tons da mesma cor: em que terço do quadradinho a face aponta (TONS em pecas.py).
	vec2 terco = fract(UV * vec2(textureSize(paleta, 0)));
	if (terco.x < 0.33) {
		c *= 0.72;  // sombra: gola, punho, barra
	} else if (terco.x > 0.67) {
		// de cima para baixo: rubor, lábio e linha da boca
		c *= terco.y < 0.33 ? vec3(1.0, 0.85, 0.82) : (terco.y < 0.67 ? vec3(0.80, 0.50, 0.47) : vec3(0.55, 0.33, 0.31));
	}
	// Luz de máquina e aviso saem na cor exata da paleta. Somar emissão à cor
	// iluminada estourava o âmbar para amarelo.
	ALBEDO = luz ? vec3(0.0) : c;
	EMISSION = luz ? c : vec3(0.0);
	ROUGHNESS = 1.0;
}
