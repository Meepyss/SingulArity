class_name Icones
extends RefCounted
## Ícones da interface: traços em grade de 24 x 24, desenhados para este jogo.

const TRACOS := {
	"painel": "M4 4h7v9H4zM13 4h7v5h-7zM13 11h7v9h-7zM4 15h7v5H4z",
	"mundo": "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M3 12h18M12 3c-5 5-5 13 0 18M12 3c5 5 5 13 0 18",
	"pessoas": "M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7M3 20c0-4 2.5-6 6-6s6 2 6 6M16 5a3 3 0 0 1 0 6M17 14c2.5.5 4 2.5 4 6",
	"fundador": "M12 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7M5 20c0-4 3-6 7-6s7 2 7 6zM12 14v6M10 14l2 2.5 2-2.5",
	"compute": "M7 7h10v10H7zM10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4",
	"pesquisa": "M10 3h4M11 3v6l-6 10c-.5 1 0 2 1 2h12c1 0 1.5-1 1-2L13 9V3M8 15h8",
	"modelos": "M12 3l8 4.5v9L12 21l-8-4.5v-9zM4 7.5l8 4.5 8-4.5M12 12v9",
	"produtos": "M4 8l8-4 8 4v8l-8 4-8-4zM8 6l8 4v4M4 8l8 4 8-4M12 12v8",
	"mercado": "M4 20h16M6 20v-6M11 20V9M16 20V4",
	"financas": "M3 7h18v11H3zM12 10a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5M6 10v5M18 10v5",
	"estrategia": "M5 21V4M5 4h13l-3 4 3 4H5",
	"invest": "M3 9h18v11H3zM9 9V5h6v4M3 14h18",
	"conquistas": "M7 4h10v6a5 5 0 0 1-10 0zM7 6H4c0 3 1 5 3.5 5M17 6h3c0 3-1 5-3.5 5M12 15v4M8 20h8",
	"construir": "M4 20l8-8M10 6l4-3 7 7-3 4-3-3-3 3-3-3 3-3z",
	"avisos": "M12 3l6 9-6 9-6-9zM12 9v4",
	"placar": "M3 20h18M5 20v-7h4v7M10 20V5h4v15M15 20v-10h4v10",
	"log": "M4 6h2M9 6h11M4 12h2M9 12h11M4 18h2M9 18h11",
	"area_arquitetura": "M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5",
	"area_treino": "M4 4v16h16M7 6c1 8 5 10 12 10",
	"area_dados": "M5 6c0-4 14-4 14 0s-14 4-14 0v12c0 4 14 4 14 0V6M5 12c0 4 14 4 14 0",
	"area_alinhamento": "M12 3l8 3v6c0 5-4 8-8 9-4-1-8-4-8-9V6zM8.5 12l2.5 2.5 4.5-5",
	"area_eficiencia": "M13 3L5 14h6l-1 7 8-11h-6z",
	"area_produto": "M4 5h16v11h-9l-4 4v-4H4zM8 9h8M8 12h5",
	"aposta_record": "M12 3c4 3 5 7 4 12H8C7 10 8 6 12 3zM8 11l-3 4v3l3-2M16 11l3 4v3l-3-2M12 8.5v.1M10 18l2 3 2-3",
	"aposta_share": "M4 10v4h3l9 5V5l-9 5zM19 9c1.5 1.5 1.5 4.5 0 6M8 14l1 6h3l-1-4",
	"aposta_research": "M10 3h4M11 3v6l-6 10c-.5 1 0 2 1 2h12c1 0 1.5-1 1-2L13 9V3M8 15h8",
	"aposta_contract": "M3 9l9-5 9 5zM5 9v8M10 9v8M14 9v8M19 9v8M4 17h16M3 20h18",
	"mesa": "M3 9h18M5 9v11M19 9v11M9 9V4h7v5M13 13h6",
	"sofa": "M6 11V7a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v4M4 11a2 2 0 0 1 2 2v2h12v-2a2 2 0 1 1 2 2v3H4v-3a2 2 0 0 1 0-4M6 18v2M18 18v2",
	"quadro": "M4 4h16v11H4zM8 20l4-5 4 5M8 8h5M8 11h8",
	"salas": "M4 4h16v16h-6M4 4v16h5M4 12h7M15 12h5M9 20a5 5 0 0 1 5-5v5",
	"datacenter": "M5 3h14v5H5zM5 9.5h14v5H5zM5 16h14v5H5zM8 5.5h.1M8 12h.1M8 18.5h.1M12 5.5h4M12 12h4M12 18.5h4",
	"predio": "M5 21V4h10v17M15 9h4v12M3 21h18M8 8h1M11 8h1M8 12h1M11 12h1M8 16h1M11 16h1",
	"marca": "M5 21V3M5 4h14l-3 4.5L19 13H5",
	"desfazer": "M8 5L4 9l4 4M4 9h10a5.5 5.5 0 0 1 0 11H9",
	"mover": "M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3",
	"girar": "M19 12a7 7 0 1 1-2.5-5.4M17 2.5v4.5h-4.5",
	"copiar": "M8 8h12v12H8zM16 8V4H4v12h4",
	"vender": "M5 7h14M9 7V4h6v3M7 7l1 13h8l1-13M10.5 11v5M13.5 11v5",
	"guardar": "M4 13v7h16v-7M4 13h5l1.5 2.5h3L15 13h5M12 3v8M8.5 7.5L12 11l3.5-3.5",
	"voltar": "M10 6l-6 6 6 6M4 12h16",
	"fechar": "M6 6l12 12M18 6L6 18",
	"ajuda": "M9 9a3 3 0 1 1 4.5 2.6c-1 .6-1.5 1.2-1.5 2.4M12 17.5v.1",
	"canto": "M20 9L9 20M20 15l-5 5",
	"gloss": "M5 4h11a3 3 0 0 1 3 3v13H8a3 3 0 0 1-3-3zM9 8h6M9 12h6",
}

## Cores dos SVGs das conquistas, trocadas pelas do tema ao desenhar.
const CONQUISTA_TRACO := "#2C3230"
const CONQUISTA_CHEIO := "#FFB000"
const CONQUISTA_PAPEL := "#FFFDF7"

static var _cache := {}


## Textura branca do ícone; a cor vem do modulate de quem usa.
static func textura(nome: String, lado: int = 22) -> Texture2D:
	var chave := "%s_%d" % [nome, lado]
	if not _cache.has(chave):
		var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24'><path d='%s' fill='none' stroke='#fff' stroke-width='1.8' stroke-linecap='round' stroke-linejoin='round'/></svg>" % TRACOS[nome]
		var img := Image.new()
		# Desenha no dobro do tamanho para continuar nítido em tela de alta densidade.
		img.load_svg_from_string(svg, lado * 2 / 24.0)
		_cache[chave] = ImageTexture.create_from_image(img)
	return _cache[chave]


## Ícone próprio de uma conquista ("secreta" para a que não se revela). O desenho
## vem de assets/conquistas/<id>.svg, em três cores que aqui viram as do tema.
## Apagado, troca o âmbar por areia e o grafite por cinza.
static func conquista(id: String, acesa: bool) -> Texture2D:
	var chave := "conquista_%s_%s" % [id, acesa]
	if not _cache.has(chave):
		var svg := FileAccess.get_file_as_string("res://assets/conquistas/%s.svg" % id)
		var cores := {
			CONQUISTA_TRACO: UIKit.TEXT if acesa else UIKit.MUTED,
			CONQUISTA_CHEIO: UIKit.PRESSED if acesa else UIKit.LINE,
			CONQUISTA_PAPEL: UIKit.CARD,
		}
		for de in cores:
			svg = svg.replacen(de, "#" + cores[de].to_html(false))
		var img := Image.new()
		img.load_svg_from_string(svg, 2.0)
		_cache[chave] = ImageTexture.create_from_image(img)
	return _cache[chave]


## Marca de uma fornecedora, nas cores dela. O desenho vem de
## assets/fornecedoras/<id>.svg e vale nos dois temas, por isso não troca de cor.
static func fornecedora(id: String, lado: int = 22) -> TextureRect:
	var chave := "fornecedora_%s_%d" % [id, lado]
	if not _cache.has(chave):
		var img := Image.new()
		img.load_svg_from_string(FileAccess.get_file_as_string("res://assets/fornecedoras/%s.svg" % id), lado * 2 / 48.0)
		_cache[chave] = ImageTexture.create_from_image(img)
	return _quadro(_cache[chave], lado)


## Caixinha de seleção de 18 px, vazia ou marcada.
static func caixa(marcada: bool, fundo: Color, traco: Color) -> Texture2D:
	var svg := "<rect x='1.5' y='1.5' width='15' height='15' rx='3' fill='#%s' stroke='#%s' stroke-width='1.5'/>" % [fundo.to_html(false), traco.to_html(false)]
	if marcada:
		svg += "<path d='M5 9.2l2.8 2.8L13 6.4' fill='none' stroke='#%s' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'/>" % traco.to_html(false)
	return _do_svg(svg, 18)


## Puxador redondo das barras deslizantes.
static func puxador(fundo: Color, traco: Color) -> Texture2D:
	return _do_svg("<circle cx='9' cy='9' r='7' fill='#%s' stroke='#%s' stroke-width='2'/>" % [fundo.to_html(false), traco.to_html(false)], 18)


## O dobro de pontos no mesmo tamanho: continua nítido com a interface em 125%.
static func _do_svg(corpo: String, lado: int) -> Texture2D:
	var img := Image.new()
	img.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d'>%s</svg>" % [lado, lado, corpo], 2.0)
	var t := ImageTexture.create_from_image(img)
	t.set_size_override(Vector2i(lado, lado))
	return t


static func limpar() -> void:
	_cache.clear()


static func novo(nome: String, cor: Color, lado: int = 22) -> TextureRect:
	var r := _quadro(textura(nome, lado), lado)
	r.modulate = cor
	return r


static func _quadro(tex: Texture2D, lado: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(lado, lado)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
