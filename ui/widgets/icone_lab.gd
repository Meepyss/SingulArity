class_name IconeLab
extends Control
## Ícone de um laboratório, desenhado em SVG a partir das peças escolhidas (ver
## IconSystem). A inicial do nome é a única peça escrita com a fonte do jogo.

## Abaixo disto o padrão e a borda viram ruído: ficam só forma, fundo e símbolo.
const LADO_COM_DETALHE := 28
## Escala do símbolo no ícone pequeno: maior, e sem ligar para a escolhida.
const ESCALA_PEQUENA := 1.5
## Tamanho da inicial em relação ao ícone, antes da escala escolhida.
const LETRA := 0.5

static var _cache := {}

var _data: DataRegistry
var _icone: Dictionary
var _lab := "player"
var _nome := ""


func _init(data: DataRegistry, icone: Dictionary, nome: String, lado: int, lab_id: String = "player") -> void:
	_data = data
	_lab = lab_id
	custom_minimum_size = Vector2(lado, lado)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE
	mostrar(icone, nome)


## O ícone de um lab da partida aberta.
static func do_lab(lab_id: String, lado: int) -> IconeLab:
	var sim := GameState.sim
	return IconeLab.new(sim.data, IconSystem.icon_of(sim, lab_id), SpotlightSystem.lab_name(sim, lab_id), lado, lab_id)


func mostrar(icone: Dictionary, nome: String) -> void:
	_icone = icone
	_nome = nome
	queue_redraw()


func _draw() -> void:
	if _icone.is_empty():
		return
	var lado := custom_minimum_size.x
	var fundo := UIKit.lab_color(_lab)
	draw_texture_rect(textura(_data, _icone, fundo, int(lado)), Rect2(Vector2.ZERO, custom_minimum_size), false)
	if IconSystem.option(_data, "symbol", _icone.symbol).path != "":
		return
	var letra := _nome.strip_edges().left(1).to_upper()
	var fonte := UIKit.heading_font
	var tamanho := roundi(lado * LETRA * _escala(_data, _icone, lado >= LADO_COM_DETALHE))
	var largura := fonte.get_string_size(letra, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho).x
	draw_set_transform(custom_minimum_size / 2.0, deg_to_rad(_giro(_data, _icone)))
	draw_string(fonte, Vector2(-largura / 2.0, tamanho * 0.35), letra, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho,
		IconSystem.colors(_data, _icone, fundo).ink)
	draw_set_transform(Vector2.ZERO)


static func _escala(data: DataRegistry, icone: Dictionary, detalhe: bool) -> float:
	return (float(IconSystem.option(data, "size", icone.size).scale) if detalhe else ESCALA_PEQUENA) * float(IconSystem.option(data, "shape", icone.shape).fit)


static func _giro(data: DataRegistry, icone: Dictionary) -> float:
	return float(IconSystem.option(data, "turn", icone.turn).degrees)


static func textura(data: DataRegistry, icone: Dictionary, lab: Color, lado: int) -> Texture2D:
	var corpo := svg(data, icone, lab, lado >= LADO_COM_DETALHE)
	var chave := "%d|%s" % [lado, corpo]
	if not _cache.has(chave):
		var img := Image.new()
		# O dobro de pontos: continua nítido com a interface em 125%.
		img.load_svg_from_string(corpo, lado * 2.0 / 48.0)
		_cache[chave] = ImageTexture.create_from_image(img)
	return _cache[chave]


static func svg(data: DataRegistry, icone: Dictionary, lab: Color, detalhe: bool = true) -> String:
	var c := IconSystem.colors(data, icone, lab)
	var forma: String = IconSystem.option(data, "shape", icone.shape).path
	var simbolo := IconSystem.option(data, "symbol", icone.symbol)
	var b := "<clipPath id='forma'><path d='%s'/></clipPath><path d='%s' fill='%s'/>" % [forma, forma, _hex(c.color)]
	if detalhe:
		b += "<g clip-path='url(#forma)'>"
		var padrao: String = IconSystem.option(data, "pattern", icone.pattern).path
		if padrao != "":
			b += "<path d='%s' fill='%s' fill-rule='evenodd'/>" % [padrao, _hex(c.detail)]
		# Só a metade de dentro do traço aparece: a forma corta o resto.
		var cor: Color = c.ink
		for w in IconSystem.option(data, "border", icone.border).widths:
			b += "<path d='%s' fill='none' stroke='%s' stroke-width='%s'/>" % [forma, _hex(cor), float(w) * 2.0]
			cor = c.color if cor == c.ink else c.ink
		b += "</g>"
	# Fio neutro: ícone branco não some no card claro, nem preto no tema escuro.
	b += "<path d='%s' fill='none' stroke='%s' stroke-width='1' opacity='0.4'/>" % [forma, _hex(UIKit.MUTED)]
	if simbolo.path != "":
		b += "<g transform='translate(24 24) rotate(%s) scale(%s)' fill='%s'><path d='%s' fill-rule='evenodd'/>" % [
			_giro(data, icone), _escala(data, icone, detalhe), _hex(c.ink), simbolo.path]
		if simbolo.has("over"):
			b += "<path d='%s'/>" % simbolo.over
		b += "</g>"
	return "<svg xmlns='http://www.w3.org/2000/svg' width='48' height='48' viewBox='0 0 48 48'>%s</svg>" % b


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)
