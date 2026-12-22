class_name LogoLab
extends Control
## Logo de um laboratório, desenhada em SVG a partir das peças escolhidas (ver
## LogoSystem). A inicial do nome é a única peça escrita com a fonte do jogo.

## Abaixo disto o padrão e a borda viram ruído: ficam só forma, fundo e símbolo.
const LADO_COM_DETALHE := 28
## Escala do símbolo na logo pequena: maior, e sem ligar para a escolhida.
const ESCALA_PEQUENA := 1.5
## Tamanho da inicial em relação ao logo, antes da escala escolhida.
const LETRA := 0.5

const CACHE_MAX := 400

static var _cache := {}

var _data: DataRegistry
var _logo: Dictionary
var _lab := "player"
var _nome := ""


func _init(data: DataRegistry, logo: Dictionary, nome: String, lado: int, lab_id: String = "player") -> void:
	_data = data
	_lab = lab_id
	custom_minimum_size = Vector2(lado, lado)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE
	mostrar(logo, nome)


## A logo de um lab da partida aberta.
static func do_lab(lab_id: String, lado: int) -> LogoLab:
	var sim := GameState.sim
	var nome := SpotlightSystem.lab_name(sim, lab_id)
	var logo := LogoLab.new(sim.data, LogoSystem.logo_of(sim, lab_id), nome, lado, lab_id)
	logo.tooltip_text = "Logo: %s" % nome
	logo.mouse_filter = MOUSE_FILTER_PASS
	return logo


func mostrar(logo: Dictionary, nome: String) -> void:
	_logo = logo
	_nome = nome
	queue_redraw()


func _draw() -> void:
	if _logo.is_empty():
		return
	var lado := custom_minimum_size.x
	var fundo := UIKit.lab_color(_lab)
	draw_texture_rect(textura(_data, _logo, fundo, int(lado)), Rect2(Vector2.ZERO, custom_minimum_size), false)
	if LogoSystem.path_of(_data, _logo, "symbol") != "":
		return
	var letra := _nome.strip_edges().left(1).to_upper()
	var fonte := UIKit.heading_font
	var tamanho := roundi(lado * LETRA * _escala(_data, _logo, lado >= LADO_COM_DETALHE))
	var largura := fonte.get_string_size(letra, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho).x
	draw_set_transform(custom_minimum_size / 2.0, deg_to_rad(_giro(_data, _logo)))
	draw_string(fonte, Vector2(-largura / 2.0, tamanho * 0.35), letra, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho,
		LogoSystem.colors(_data, _logo, fundo).ink)
	draw_set_transform(Vector2.ZERO)


static func _escala(data: DataRegistry, logo: Dictionary, detalhe: bool) -> float:
	var cabe := 1.0 if LogoSystem.is_free(logo, "shape") else float(LogoSystem.option(data, "shape", logo.shape).fit)
	return (float(LogoSystem.option(data, "size", logo.size).scale) if detalhe else ESCALA_PEQUENA) * cabe


## Do desenho do símbolo, centrado no zero, para a grade de 48 da logo.
static func posicao_do_simbolo(data: DataRegistry, logo: Dictionary) -> Transform2D:
	return Transform2D(deg_to_rad(_giro(data, logo)), Vector2.ONE * _escala(data, logo, true), 0.0, Vector2(24, 24))


static func _giro(data: DataRegistry, logo: Dictionary) -> float:
	return float(LogoSystem.option(data, "turn", logo.turn).degrees)


static func textura(data: DataRegistry, logo: Dictionary, lab: Color, lado: int) -> Texture2D:
	var corpo := svg(data, logo, lab, lado >= LADO_COM_DETALHE)
	var chave := "%d|%s" % [lado, corpo]
	if not _cache.has(chave):
		if _cache.size() >= CACHE_MAX:
			_cache.clear()  # arrastar um vértice gera um desenho por movimento
		var img := Image.new()
		# O dobro de pontos: continua nítido com a interface em 125%.
		img.load_svg_from_string(corpo, lado * 2.0 / 48.0)
		_cache[chave] = ImageTexture.create_from_image(img)
	return _cache[chave]


static func svg(data: DataRegistry, logo: Dictionary, lab: Color, detalhe: bool = true) -> String:
	var c := LogoSystem.colors(data, logo, lab)
	var forma: String = LogoSystem.path_of(data, logo, "shape")
	var simbolo := LogoSystem.path_of(data, logo, "symbol")
	var b := "<clipPath id='forma'><path d='%s'/></clipPath><path d='%s' fill='%s'/>" % [forma, forma, _hex(c.color)]
	if detalhe:
		b += "<g clip-path='url(#forma)'>"
		var padrao: String = LogoSystem.option(data, "pattern", logo.pattern).path
		if padrao != "":
			b += "<path d='%s' fill='%s' fill-rule='evenodd'/>" % [padrao, _hex(c.detail)]
		# Só a metade de dentro do traço aparece: a forma corta o resto.
		var cor: Color = c.ink
		for w in LogoSystem.option(data, "border", logo.border).widths:
			b += "<path d='%s' fill='none' stroke='%s' stroke-width='%s'/>" % [forma, _hex(cor), float(w) * 2.0]
			cor = c.color if cor == c.ink else c.ink
		b += "</g>"
	# Fio neutro: logo branca não some no card claro, nem preto no tema escuro.
	b += "<path d='%s' fill='none' stroke='%s' stroke-width='1' opacity='0.4'/>" % [forma, _hex(UIKit.MUTED)]
	if simbolo != "":
		b += "<g transform='translate(24 24) rotate(%s) scale(%s)' fill='%s'><path d='%s' fill-rule='evenodd'/>" % [
			_giro(data, logo), _escala(data, logo, detalhe), _hex(c.ink), simbolo]
		var por_cima: String = LogoSystem.option(data, "symbol", logo.symbol).get("over", "")
		if por_cima != "":
			b += "<path d='%s'/>" % por_cima
		b += "</g>"
	return "<svg xmlns='http://www.w3.org/2000/svg' width='48' height='48' viewBox='0 0 48 48'>%s</svg>" % b


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)
