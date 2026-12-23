class_name Pecas
extends RefCounted
## Catálogo das peças 3D feitas no Blender (fonte: arte/blender/pecas.py).
## Entrega a malha já com o material comum e monta o MultiMesh de um tipo.
## Só apresentação: nada daqui entra na simulação.

const PASTA := "res://assets/modelos/"

## Limite de triângulos por peça. Estimativa para 200 avatares e 2.000 racks num
## vídeo integrado; confira com prototipos/mundo3d/bench.gd --pecas=1.
const LIMITES := {
	"mesa": 350, "cadeira": 300, "rack": 300,
	"avatar_em_pe": 1325, "avatar_sentado": 1325,
	"rosto_redondo": 800, "rosto_oval": 800, "rosto_quadrado": 800, "rosto_fino": 800,
	"cabelo_curto": 450, "cabelo_coque": 475, "cabelo_longo": 450, "cabelo_raspado": 350,
	"cabelo_cacheado": 750, "cabelo_rabo": 450, "cabelo_topete": 450, "cabelo_franja": 450,
	"roupa_blazer": 300, "roupa_moletom": 320, "roupa_colete": 320, "barba": 200,
	"acess_oculos": 220, "acess_fone": 320, "acess_cachecol": 180,
	"refeicao": 150, "caneca": 150,
	"planta": 350, "arvore": 450, "quadro": 100,
	"parede": 50, "parede_baixa": 50, "parede_janela": 50, "coluna": 50, "coluna_baixa": 50,
	"piso_escritorio": 4, "piso_datacenter": 4, "chao_gramado": 2, "chao_caminho": 2, "chao_obra": 2,
	"antena": 550, "guindaste": 550, "placa_terreno": 100,
	"aviso_grave": 50, "aviso_atencao": 350, "insignia_lider": 150,
	"mesa_dupla": 350, "estacao_pesquisa": 350, "estacao_agentes": 600, "mesa_supervisao": 400,
	"luminaria": 150, "sofa": 400, "copa": 500, "pebolim": 400, "aquario": 150,
	"quadro_pe": 150, "estante": 400, "mesa_reuniao": 900, "tapete": 6, "piso_carpete": 4,
	"trofeu_equipe": 400, "trofeu_modelo": 300, "trofeu_receita": 500, "trofeu_gpu": 250, "trofeu_produto": 250, "trofeu_lider": 350, "sino": 300,
	"trofeu_paper": 250, "trofeu_globo": 600, "trofeu_foguete": 400, "trofeu_robo": 450, "trofeu_escudo": 250, "trofeu_garagem": 300,
	"emblema_nucleo": 500, "emblema_camadas": 500, "emblema_prisma": 500, "emblema_orbita": 500, "emblema_chip": 500, "emblema_broto": 500,
	"letreiro": 400, "base_escultura": 100, "celula_ok": 2, "celula_ruim": 6,
	"celula_grade": 16, "celula_origem": 24, "seta_frente": 2,
	"dc_ar": 400, "dc_liquida": 500, "dc_switch": 450, "dc_transformador": 500, "dc_caixote": 200,
	"dc_gerador": 400, "dc_baterias": 500, "aviso_conserto": 120, "aviso_energia": 100, "poca": 30,
	"piso_apagado": 6, "parede_apagada": 50, "divisa_apagada": 50, "placa_aluga": 250,
	"calor_frio": 20, "calor_morno": 20, "calor_quente": 20, "rede_ligada": 50,
	"divisoria": 50, "divisoria_poste": 50, "divisoria_porta": 250,
	"placa_simples": 100, "placa_pesquisa": 100, "placa_treino": 100, "placa_produto": 100, "placa_seguranca": 100, "placa_reuniao": 100, "placa_copa": 100,
	"ruido_medio": 12, "ruido_alto": 20,
	"predio_garagem": 900, "predio_andar": 900, "predio_comercial": 1300, "predio_sede": 1500, "predio_campus": 2600,
	"predio_bairro": 1000, "predio_avenida": 1400, "predio_parque": 2200,
	"chao_neve": 2, "chao_areia": 2, "chao_patio": 2, "chao_mar": 2,
	"montanha": 150, "pinheiro": 150, "rocha": 100, "cacto": 200, "painel_solar": 100, "galpao": 100, "chamine": 250,
	"torre_energia": 450, "conteineres": 450, "palmeira": 400,
	"mochila": 200, "balao_bom": 400, "balao_ruim": 400,
	"pensa_salario": 50, "pensa_ritmo": 50, "pensa_ruido": 50, "pensa_mesa": 50, "pensa_conforto": 50, "pensa_colega": 50, "pensa_equipe": 50,
	"pensa_lider": 50, "pensa_foco": 50, "pensa_robo": 50, "pensa_desejo": 50, "pensa_sala": 50, "pensa_cultura": 50,
}
const CABELOS := ["cabelo_curto", "cabelo_coque", "cabelo_longo", "cabelo_raspado", "cabelo_cacheado", "cabelo_rabo", "cabelo_topete", "cabelo_franja"]
const ROSTOS := ["rosto_redondo", "rosto_oval", "rosto_quadrado", "rosto_fino"]
const UM_DE_OCULOS_A_CADA := 5
const EQUIPES := {"research": 0, "training": 1, "product": 2, "": 3, "safety": 8}
enum Luz { APAGADA, LIGADA, FALHA }
## O que o corpo está fazendo; o shader mexe braços e pernas (ver peca.gdshader).
enum Gesto { PARADO, ANDAR, CANECA, DIGITAR, COMER, JOGAR, ACENAR, CARREGAR, CONVERSAR, ESCREVER, ACENAR_SENTADO }

static var _malhas := {}


## Camadas do fundador sobre o avatar comum, na mesma posição dele.
static func do_fundador(look: Dictionary) -> Array:
	return [look.rosto, look.cabelo, look.barba, look.roupa, look.acessorio].filter(func(n): return n != "")


## Rosto, cabelo e óculos de alguém da equipe. Saem do id: a mesma pessoa tem
## sempre a mesma cara, sem gastar sorteio da partida nem espaço no save.
static func da_equipe(id: String) -> Array:
	var h := _embaralhar(id)
	var r := [ROSTOS[h / 128 % ROSTOS.size()], CABELOS[h % CABELOS.size()]]
	if h / 512 % UM_DE_OCULOS_A_CADA == 0:
		r.append("acess_oculos")
	return r


## Os ids são sequenciais e o hash de texto de vizinhos quase não muda: sem a
## segunda passada, quem chega junto sai com a mesma pele e o mesmo cabelo.
static func _embaralhar(id: String) -> int:
	return hash(hash(id))


static func cor_da_equipe(id: String, equipe: String) -> Color:
	var h := _embaralhar(id)
	return variacao(EQUIPES[equipe], h / 8 % 4, h / 32 % 4)


## Roupa e cabelo do fundador têm cores próprias, fora das cores de equipe.
static func cor_fundador(look: Dictionary) -> Color:
	return variacao(4 + int(look.cor_roupa), int(look.pele), int(look.cor_cabelo))


static func malha(nome: String) -> Mesh:
	if nome == Logo3D.PECA:
		return Logo3D.malha()
	if not _malhas.has(nome):
		var cena: Node = load(PASTA + nome + ".glb").instantiate()
		var no: MeshInstance3D = cena if cena is MeshInstance3D else cena.find_children("*", "MeshInstance3D", true, false)[0]
		var m: Mesh = no.mesh.duplicate()
		m.surface_set_material(0, load(PASTA + "peca.tres"))
		_malhas[nome] = m
		cena.free()
	return _malhas[nome]


## Cores da marca do lab, valem para todas as peças.
static func pintar(marca: Color, parede: Color) -> void:
	var m: ShaderMaterial = load(PASTA + "peca.tres")
	m.set_shader_parameter("marca", marca)
	m.set_shader_parameter("parede", parede)


## Relógio dos gestos e lâmpadas do escritório, iguais para todas as peças.
static func ambiente(tempo: float, sala: Rect2, lampadas: float) -> void:
	var m: ShaderMaterial = load(PASTA + "peca.tres")
	m.set_shader_parameter("tempo", tempo)
	m.set_shader_parameter("sala", Vector4(sala.position.x, sala.position.y, sala.end.x, sala.end.y))
	m.set_shader_parameter("lampadas", lampadas)


## Cor da pessoa com o gesto dela. `fase` (0 a 1) tira todo mundo do mesmo passo.
static func com_gesto(cor: Color, gesto: Gesto, fase: float) -> Color:
	return Color(cor.r, cor.g, cor.b, gesto + clampf(fase, 0.0, 0.99))


static func existe(nome: String) -> bool:
	return ResourceLoader.exists(PASTA + nome + ".glb")


## Dados por instância lidos pelo shader.
static func variacao(equipe: int = 3, pele: int = 0, cabelo: int = 0, luz: Luz = Luz.LIGADA) -> Color:
	return Color(equipe, pele, cabelo, luz)


## Todas as cópias de uma peça numa chamada de desenho. `dados` tem um Color de
## variacao() por instância; vazio usa o padrão, com as luzes ligadas.
static func varias(nome: String, onde: Array, dados: Array = []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = malha(nome)
	mm.instance_count = onde.size()
	for i in onde.size():
		mm.set_instance_transform(i, onde[i])
		mm.set_instance_custom_data(i, dados[i] if i < dados.size() else variacao())
	var no := MultiMeshInstance3D.new()
	no.name = nome
	no.multimesh = mm
	# A sombra do nariz caía na boca e parecia bigode. A da cabeça sai de um miolo
	# simples dentro do corpo, que também custa bem menos triângulos.
	if nome in ROSTOS:
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return no
