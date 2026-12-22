class_name Neuronio
extends Button
## Uma técnica na rede da aba Pesquisa: círculo com o ícone da área, etiqueta com
## o número que importa agora e o nome embaixo. Também desenha a legenda.
##
## Cada situação tem forma própria, além da cor: cheio, anel de progresso,
## contorno grosso, contorno fino, tracejado, X e etiqueta de nível.

const CELULA := Vector2(150, 68)
const RAIO := 16.0
const CENTRO := Vector2(CELULA.x / 2.0, 19.0)
## Acima disto o nome vai para duas linhas, para não encostar no do vizinho.
const LARGURA_LINHA := CELULA.x - 10.0
## Anel de fora: técnica escolhida na spec de cada modelo.
const RAIO_MODELO := RAIO + 3.5
const FONTE := 12
const LINHA := 13.0

## Estado da técnica -> token de cor do tema (UIKit.TECH_COLORS).
const TOKENS := {
	ResearchSystem.Status.DONE: "link_done",
	ResearchSystem.Status.RESEARCHING: "researching",
	ResearchSystem.Status.AVAILABLE: "available",
	ResearchSystem.Status.LOCKED_PREREQ: "locked_prereq",
	ResearchSystem.Status.LOCKED_YEAR: "locked_year",
	ResearchSystem.Status.LOCKED_BRANCH: "locked_branch",
	ResearchSystem.Status.LOCKED_AREA: "locked_area",
}

var situacao := ResearchSystem.Status.LOCKED_PREREQ
var icone := ""
var de_modelo := false
var etiqueta := ""
var na_fila := 0       # posição na fila, 0 = fora dela
var progresso := 0.0   # 0 a 1
var linhas: Array[String] = []


func _init() -> void:
	size = CELULA
	custom_minimum_size = CELULA
	flat = true
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for estado in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(estado, StyleBoxEmpty.new())


## O nome em uma linha ou, se for comprido, em duas de larguras parecidas.
static func quebrar(texto: String) -> Array[String]:
	var out: Array[String] = [texto]
	if largura(texto) <= LARGURA_LINHA:
		return out
	var menor := INF
	var palavras := texto.split(" ")
	for i in range(1, palavras.size()):
		var cima := " ".join(palavras.slice(0, i))
		var baixo := " ".join(palavras.slice(i))
		var maior := maxf(largura(cima), largura(baixo))
		if maior < menor:
			menor = maior
			out = [cima, baixo]
	return out


static func largura(texto: String) -> float:
	return UIKit._body_font.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.font_size(FONTE)).x


func _draw() -> void:
	if is_hovered() or has_focus():
		draw_circle(CENTRO, RAIO + 7.0, Color(UIKit.PRESSED, 0.28), true, -1.0, true)
		if has_focus():
			draw_circle(CENTRO, RAIO + 7.0, UIKit.ACCENT, false, 1.5, true)
	corpo(self, CENTRO, situacao, icone, de_modelo, progresso)
	if etiqueta != "":
		_etiqueta(etiqueta, CENTRO + Vector2(0, RAIO), UIKit.CARD, UIKit.TEXT)
	if na_fila > 0:
		_etiqueta(str(na_fila), CENTRO + Vector2(RAIO + 3.0, -RAIO + 5.0), UIKit.ACCENT, UIKit.CARD)
	var cor := UIKit.MUTED if situacao in [ResearchSystem.Status.LOCKED_PREREQ, ResearchSystem.Status.LOCKED_YEAR,
		ResearchSystem.Status.LOCKED_BRANCH] else UIKit.TEXT
	var tamanho := UIKit.font_size(FONTE)
	for i in linhas.size():
		var onde := Vector2((CELULA.x - largura(linhas[i])) / 2.0, CENTRO.y + RAIO + 18.0 + i * LINHA)
		# Tarja na cor do fundo: sem ela, uma conexão que passa atrás risca o nome.
		draw_rect(Rect2(onde.x - 3.0, onde.y - LINHA + 3.0, largura(linhas[i]) + 6.0, LINHA), Color(UIKit.CARD, 0.88))
		draw_string(UIKit._body_font, onde, linhas[i], HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho, cor)


func _etiqueta(texto: String, centro: Vector2, fundo: Color, cor: Color) -> void:
	var l := largura(texto)
	var caixa := UIKit.control_box(fundo, UIKit.BORDER, 0)
	caixa.set_corner_radius_all(7)
	draw_style_box(caixa, Rect2(centro - Vector2(l / 2.0 + 5.0, 7.0), Vector2(l + 10.0, 14.0)))
	draw_string(UIKit._body_font, centro + Vector2(-l / 2.0, 4.5), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, UIKit.font_size(FONTE), cor)


## O círculo, em qualquer CanvasItem que esteja se desenhando.
static func corpo(em: CanvasItem, centro: Vector2, st: ResearchSystem.Status, p_icone: String, modelo: bool, p_progresso: float = 0.0) -> void:
	var feito := st == ResearchSystem.Status.DONE
	# Fundo opaco: as conexões que passam atrás não aparecem dentro do neurônio.
	em.draw_circle(centro, (RAIO_MODELO if modelo else RAIO) + 1.5, UIKit.CARD, true, -1.0, true)
	em.draw_circle(centro, RAIO, UIKit.TECH_COLORS[TOKENS[st]], true, -1.0, true)
	var traco := UIKit.MUTED
	match st:
		ResearchSystem.Status.DONE:
			traco = UIKit.TECH_COLORS.link_done
		ResearchSystem.Status.RESEARCHING:
			traco = UIKit.ACCENT
			em.draw_circle(centro, RAIO, UIKit.TECH_COLORS.link, false, 3.0, true)
			em.draw_arc(centro, RAIO, -PI / 2.0, -PI / 2.0 + TAU * clampf(p_progresso, 0.0, 1.0), 48, traco, 4.0, true)
		ResearchSystem.Status.AVAILABLE:
			traco = UIKit.ACCENT
			em.draw_circle(centro, RAIO, traco, false, 2.5, true)
		ResearchSystem.Status.LOCKED_YEAR:
			for i in 10:
				em.draw_arc(centro, RAIO, TAU * i / 10.0, TAU * (i + 0.55) / 10.0, 6, traco, 1.0, true)
		_:
			em.draw_circle(centro, RAIO, traco, false, 1.0, true)
	if modelo:
		em.draw_circle(centro, RAIO_MODELO, traco, false, 1.0, true)
	if st == ResearchSystem.Status.LOCKED_BRANCH:
		for lado in [Vector2(5, 5), Vector2(5, -5)]:
			em.draw_line(centro - lado, centro + lado, UIKit.BAD, 2.5, true)
	elif p_icone != "":
		var cor := UIKit.CARD if feito else (UIKit.MUTED if traco == UIKit.MUTED else UIKit.TEXT)
		em.draw_texture_rect(Icones.textura(p_icone, 18), Rect2(centro - Vector2(9, 9), Vector2(18, 18)), false, cor)


## Amostra para a legenda.
static func amostra(st: ResearchSystem.Status, modelo: bool = false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2.ONE * 24.0
	c.draw.connect(func():
		c.draw_set_transform(Vector2(12, 12), 0.0, Vector2.ONE * 0.55)
		corpo(c, Vector2.ZERO, st, "", modelo, 0.6))
	return c
