extends RefCounted
## Ícones do protótipo: traços em grade de 24 x 24, desenhados para este jogo.

const TRACOS := {
	"obra": "M4 20l9-9M11 5l8 8 2-3-7-7z",
	"painel": "M4 4h7v9H4zM13 4h7v5h-7zM13 11h7v9h-7zM4 15h7v5H4z",
	"mundo": "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M3 12h18M12 3c-5 5-5 13 0 18M12 3c5 5 5 13 0 18",
	"pessoas": "M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7M3 20c0-4 2.5-6 6-6s6 2 6 6M16 5a3 3 0 0 1 0 6M17 14c2.5.5 4 2.5 4 6",
	"compute": "M7 7h10v10H7zM10 3v4M14 3v4M10 17v4M14 17v4M3 10h4M3 14h4M17 10h4M17 14h4",
	"pesquisa": "M10 3h4M11 3v6l-6 10c-.5 1 0 2 1 2h12c1 0 1.5-1 1-2L13 9V3M8 15h8",
	"modelos": "M12 3l8 4.5v9L12 21l-8-4.5v-9zM4 7.5l8 4.5 8-4.5M12 12v9",
	"mercado": "M4 20h16M6 20v-6M11 20V9M16 20V4",
	"financas": "M3 7h18v11H3zM12 10a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5M6 10v5M18 10v5",
	"estrategia": "M5 21V4M5 4h13l-3 4 3 4H5",
	"invest": "M3 9h18v11H3zM9 9V5h6v4M3 14h18",
	"gloss": "M5 4h11a3 3 0 0 1 3 3v13H8a3 3 0 0 1-3-3zM9 8h6M9 12h6",
	"mesa": "M3 9h18M5 9v10M19 9v10M9 9V4h7v5",
	"rack": "M6 3h12v18H6zM9 7h6M9 11h6M9 15h6",
	"sala": "M3 20V6h18v14M3 20h6M15 20h6M9 20v-7h6v7",
	"planta": "M8 15h8l-1 6H9zM12 15V8M12 9C8 9 6 7 6 3c4 0 6 2 6 6M12 11c3 0 5-1.5 5-5-3 0-5 2-5 5",
	"energia": "M13 3L5 14h6l-1 7 8-11h-6z",
	"frio": "M12 3v18M4 7.5l16 9M20 7.5l-16 9",
	"los": "M12 3l6 9-6 9-6-9z",
	"bola": "M12 5a7 7 0 1 0 0 14 7 7 0 0 0 0-14",
	"ok": "M5 12l5 5 9-11",
}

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


static func limpar() -> void:
	_cache.clear()


static func novo(nome: String, cor: Color, lado: int = 22) -> TextureRect:
	var r := TextureRect.new()
	r.texture = textura(nome, lado)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(lado, lado)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.modulate = cor
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
