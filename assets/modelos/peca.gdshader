shader_type spatial;
render_mode specular_disabled;
// Material único de todas as peças 3D. A cor vem da paleta (paleta.png, gerada
// por arte/blender/pecas.py): cada face da malha aponta para um quadradinho.
//
// INSTANCE_CUSTOM troca o que muda de uma instância para outra:
//   x = roupa (0 pesquisa, 1 treino, 2 produto, 3 sem equipe, 4 a 7 fundador,
//       8 segurança)
//   y = tom de pele (0 a 3)   z = cabelo (0 a 3; 4 a 7 só do fundador)
//   w = nas máquinas, estado das luzes (0 apagado, 1 ligado, 2 com falha);
//       nas pessoas, gesto na parte inteira e fase do gesto na fração
//
// Pessoas mexem braços e pernas aqui, sem esqueleto, porque MultiMesh não aceita
// um. A malha marca cada membro no segundo UV: x * 8 = 1 e 2 pernas, 3 e 4
// braços (ímpar = x negativo), 0 = não se mexe; y = quanto a junta do meio
// (joelho, cotovelo) dobra aquele vértice, de 0 a 1.

uniform sampler2D paleta : source_color, filter_nearest;
// Cores que o jogador escolhe para o lab (ver Pecas.pintar).
uniform vec3 marca : source_color = vec3(0.91, 0.59, 0.05);
uniform vec3 parede : source_color = vec3(0.90, 0.88, 0.82);

// Relógio dos gestos; para junto com o jogo.
uniform float tempo = 0.0;
// Lâmpadas do escritório: área no chão (x, z mínimos e máximos) e força, 0 a 1.
uniform vec4 sala = vec4(0.0);
uniform float lampadas = 0.0;

// Alturas das juntas do avatar em pé, em metros (ver arte/blender/pecas.py).
const float QUADRIL = 0.50;
const float JOELHO = 0.27;
const float OMBRO = 0.93;
const float COTOVELO = 0.745;
const float OMBRO_X = 0.2;

const int ANDAR = 1;
const int CANECA = 2;       // em pé, com a caneca na mão
const int DIGITAR = 3;      // sentado
const int COMER = 4;        // sentado
const int JOGAR = 5;        // em pé, braços na mesa de jogo
const int ACENAR = 6;       // andando, um braço para o alto
const int CARREGAR = 7;     // andando, com a caneca na mão
const int CONVERSAR = 8;    // em pé, mãos que explicam
const int ESCREVER = 9;     // em pé, braço no quadro
const int ACENAR_SENTADO = 10;

varying flat vec4 escolha;
varying vec3 mundo;

// Gira em torno do eixo x que passa por (altura, z = 0). Ângulo positivo leva
// para a frente o que está abaixo da junta.
void girar(inout vec3 p, inout vec3 n, float altura, float angulo) {
	float s = sin(angulo);
	float c = cos(angulo);
	p.y -= altura;
	p.yz = vec2(p.y * c + p.z * s, p.z * c - p.y * s);
	p.y += altura;
	n.yz = vec2(n.y * c + n.z * s, n.z * c - n.y * s);
}

void vertex() {
	escolha = INSTANCE_CUSTOM;
	int membro = int(UV2.x * 8.0 + 0.5);
	if (membro > 0) {
		int gesto = int(escolha.w);
		float fase = fract(escolha.w) * TAU;
		float lado = membro == 1 || membro == 3 ? 1.0 : -1.0;
		bool perna = membro < 3;
		float raiz = 0.0;   // ombro ou quadril
		float meio = 0.0;   // cotovelo ou joelho
		if (gesto == ANDAR || gesto == ACENAR || gesto == CARREGAR) {
			float passo = sin(fase) * lado;
			raiz = perna ? passo * 0.55 : -passo * 0.45;
			meio = perna ? -max(0.0, cos(fase) * lado) * 0.8 : 0.35;
			if (membro == 3 && gesto == ACENAR) {
				raiz = 2.8;
				meio = 0.1;
			} else if (membro == 3 && gesto == CARREGAR) {
				raiz = 0.15;
				meio = 1.42;
			}
		} else if (gesto == ACENAR_SENTADO && membro == 3) {
			raiz = 2.1;
			meio = -0.4;
		} else if (gesto == CONVERSAR && !perna) {
			raiz = 0.22 + 0.14 * sin(tempo * 2.3 + fase + lado);
			meio = 0.95 + 0.4 * sin(tempo * 3.4 + fase + lado * 1.3);
		} else if (gesto == ESCREVER && membro == 3) {
			raiz = 1.5 + 0.12 * sin(tempo * 1.9 + fase);
			meio = 0.35 + 0.14 * sin(tempo * 9.0 + fase);
		} else if (gesto == CANECA && membro == 3) {
			float gole = smoothstep(0.55, 0.95, sin(tempo * 1.3 + fase));
			raiz = mix(0.15, 0.7, gole);
			meio = mix(1.42, 1.5, gole);
		} else if (gesto == JOGAR && !perna) {
			raiz = 0.45 + 0.12 * sin(tempo * 9.0 * (0.8 + 0.2 * lado) + fase);
			meio = 0.75;
		} else if (gesto == DIGITAR && !perna) {
			raiz = 0.035 * sin(tempo * 11.0 + fase + lado * 1.6) * step(-0.4, sin(tempo * 0.7 + fase));
		} else if (gesto == COMER && membro == 3) {
			raiz = 0.75 * smoothstep(0.1, 0.9, sin(tempo * 2.2 + fase));
		}
		girar(VERTEX, NORMAL, perna ? JOELHO : COTOVELO, meio * UV2.y);
		girar(VERTEX, NORMAL, perna ? QUADRIL : OMBRO, raiz);
		if (membro == 3 && (gesto == ACENAR || gesto == ACENAR_SENTADO)) {
			// O braço levantado abre para o lado, longe da cabeça, e balança.
			float abre = 0.6 + 0.25 * sin(tempo * 11.0 + fase);
			vec2 ombro = vec2(-OMBRO_X, OMBRO);
			mat2 giro = mat2(vec2(cos(abre), sin(abre)), vec2(-sin(abre), cos(abre)));
			VERTEX.xy = giro * (VERTEX.xy - ombro) + ombro;
			NORMAL.xy = giro * NORMAL.xy;
		}
	}
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 cor(int coluna, int linha) {
	return texelFetch(paleta, ivec2(coluna, linha), 0).rgb;
}

// x = -(1 + vermelho * 256 + verde), y = azul, de 0 a 255. O renderizador
// Compatibility faz a luz em sRGB, então a cor vai sem conversão.
vec3 cor_solta(vec2 uv) {
	float rg = floor(-uv.x - 0.5);
	return vec3(floor(rg / 256.0), mod(rg, 256.0), uv.y) / 255.0;
}

void fragment() {
	ivec2 q = ivec2(UV * vec2(textureSize(paleta, 0)));
	bool luz = q.y == 5 || (q.y == 7 && (q.x == 2 || q.x == 3));
	if (q.y == 2) {
		int estado = int(escolha.w + 0.5);
		if (q.x == 0) {
			int roupa = int(escolha.x + 0.5);
			q = roupa == 8 ? ivec2(7, 5) : ivec2(roupa, roupa < 4 ? 3 : 6);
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
	// A logo do jogador não está na paleta: o UV negativo traz a própria cor (ver
	// Logo3D). COLOR não serve, porque o MultiMesh sem cor por cópia o zera.
	bool solta = UV.x < 0.0;
	vec3 c = solta ? cor_solta(UV) : cor(q.x, q.y);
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
	if (solta) {
		// Cor exata, sem os tons da paleta.
	} else if (terco.x < 0.33) {
		c *= 0.72;  // sombra: gola, punho, barra
	} else if (terco.x > 0.67) {
		// de cima para baixo: rubor, lábio e linha da boca
		c *= terco.y < 0.33 ? vec3(1.0, 0.85, 0.82) : (terco.y < 0.67 ? vec3(0.80, 0.50, 0.47) : vec3(0.55, 0.33, 0.31));
	}
	// Luz de máquina e aviso saem na cor exata da paleta. Somar emissão à cor
	// iluminada estourava o âmbar para amarelo.
	ALBEDO = luz ? vec3(0.0) : c;
	EMISSION = luz ? c : vec3(0.0);
	// A luz das lâmpadas é só a cor da peça somada dentro da sala: não custa
	// nenhuma luz a mais para a placa de vídeo.
	if (!luz && lampadas > 0.0 && mundo.x > sala.x && mundo.z > sala.y && mundo.x < sala.z && mundo.z < sala.w) {
		EMISSION = c * vec3(1.0, 0.86, 0.66) * 0.72 * lampadas;
	} else if (solta) {
		EMISSION = c * vec3(1.0, 0.9, 0.75) * 0.6 * lampadas;  // os refletores do letreiro
	}
	ROUGHNESS = 1.0;
}
