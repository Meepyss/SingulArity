class_name CapaModelo
extends Control
## Capa de um LLM: um planeta desenhado a partir dos dados do modelo. Ninguém
## escolhe nem guarda o desenho; o mesmo modelo dá sempre a mesma capa.
##
##   raio        parâmetros, em escala logarítmica
##   luas        MoE: oito especialistas, três acesos por vez
##   superfície  o lab, junto com a cor da faixa
##   luz         o estado: fase (treino), anel tracejado (pronto), aro âmbar (na API)
##
## Só mostra o que o jogador já pode saber: não reage à segurança real, e a
## arquitetura de um rival aparece quando a inteligência alcança a pesquisa dele.

const PREVIA := "previa"
const TREINO := "treino"
const AVALIACAO := "avaliacao"
const PRONTO := "pronto"
const NA_API := "api"
const FORA := "fora"
const NOMES := {PREVIA: "prévia do próximo treino", TREINO: "em treino", AVALIACAO: "em testes", PRONTO: "pronto para lançar", NA_API: "na API", FORA: "fora da API"}

const TEC_MOE := "mixture_of_experts"
## Abaixo desta altura o número não caberia nos 12 px mínimos de texto: a capa
## vira só o planeta e a faixa do lab, e o nome fica por conta da tela.
const ALTURA_COM_NUMERO := 72
const PASSOS_DE_TREINO := 20

static var _cache := {}

var dados: Dictionary:
	set(v):
		dados = v
		tooltip_text = descricao(v)
		queue_redraw()


func _init(p_dados: Dictionary, altura: int) -> void:
	custom_minimum_size = Vector2(roundi(altura * 52.0 / 60.0) if altura >= ALTURA_COM_NUMERO else altura, altura)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_PASS
	dados = p_dados


func _draw() -> void:
	var grande := custom_minimum_size.y >= ALTURA_COM_NUMERO
	draw_texture_rect(textura(dados, grande, int(custom_minimum_size.y)), Rect2(Vector2.ZERO, custom_minimum_size), false)
	if not grande:
		return
	var tamanho := maxi(12, roundi(custom_minimum_size.y * 0.21))
	var fonte := UIKit.number_font
	var meio := custom_minimum_size.y * 52.0 / 60.0
	var base := meio + (fonte.get_ascent(tamanho) - fonte.get_descent(tamanho)) / 2.0
	draw_string(fonte, Vector2(0, base), numero(dados.nome), HORIZONTAL_ALIGNMENT_CENTER, custom_minimum_size.x, tamanho, UIKit.COVER_COLORS.star)


# --- De onde vêm os dados ----------------------------------------------------

static func do_modelo(sim: Simulation, m: Dictionary) -> Dictionary:
	var estado := FORA
	if m.id == sim.state.active_model_id:
		estado = NA_API
	elif not m.launched:
		estado = PRONTO if ModelSystem.stage(m) == "pronto" else AVALIACAO
	return _dados(sim, "player", m.name, m.size_name, TEC_MOE in m.get("techs", []), estado)


static func do_treino(sim: Simulation) -> Dictionary:
	var t := sim.state.training
	return _dados(sim, "player", t.name, t.size_name, TEC_MOE in t.get("techs", []), TREINO, ModelSystem.progress(t))


## Prévia do modelo que ainda está na spec.
static func da_spec(sim: Simulation, spec: Dictionary, nome: String) -> Dictionary:
	var size := sim.data.get_item("model_size", str(spec.size_id))
	return _dados(sim, "player", nome, size.get("name", ""), TEC_MOE in spec.get("techs", []), PREVIA)


static func do_ranking(sim: Simulation, entrada: Dictionary) -> Dictionary:
	if entrada.lab_id == "player":
		var meu := sim.state.get_model(entrada.id)
		if not meu.is_empty():
			return do_modelo(sim, meu)
	var no_ar: bool = RivalSystem.is_active(sim, entrada.lab_id) and RivalSystem.latest_entry(sim, entrada.lab_id).get("id", "") == entrada.id
	var d := _dados(sim, entrada.lab_id, entrada.name, entrada.size_name, false, NA_API if no_ar else FORA)
	d.sabe_moe = IntelSystem.knows(sim, entrada.lab_id, "research")
	if d.sabe_moe:
		# O ranking não guarda as técnicas do rival. Ele usa todas as que já são
		# conhecimento comum para ele na data, então basta refazer essa conta.
		var rival := sim.data.get_item("rival", entrada.lab_id)
		d.moe = TEC_MOE in ResearchSystem.known_by(sim, SimDate.from_iso(entrada.date), int(rival.tech_lag_months))
	return d


static func _dados(sim: Simulation, lab: String, nome: String, size_name: String, moe: bool, estado: String, progresso: float = 1.0) -> Dictionary:
	var params := 0.1
	for z in sim.data.get_all("model_size"):
		if z.name == size_name:
			params = float(z.params_b)
	return {"lab": lab, "nome": nome, "tamanho": size_name, "params_b": params, "moe": moe, "sabe_moe": true,
		"estado": estado, "progresso": progresso}


static func descricao(d: Dictionary) -> String:
	var arq := "arquitetura desconhecida" if not d.sabe_moe else ("MoE" if d.moe else "arquitetura densa")
	return "%s: %s parâmetros · %s · %s" % [d.nome, d.tamanho, arq, NOMES[d.estado]]


## O que vai na faixa: a versão no fim do nome ou, sem ela, a inicial.
static func numero(nome: String) -> String:
	var i := nome.length()
	while i > 0 and nome[i - 1] in "0123456789":
		i -= 1
	return nome.substr(i).right(4) if i < nome.length() else nome.left(1).to_upper()


# --- Desenho -----------------------------------------------------------------

static func textura(d: Dictionary, grande: bool, altura: int) -> Texture2D:
	var corpo := svg(d, grande)
	var chave := "%d|%s" % [altura, corpo]
	if not _cache.has(chave):
		var img := Image.new()
		# O dobro de pontos: continua nítido com a interface em 125%.
		img.load_svg_from_string(corpo, altura * 2.0 / (60.0 if grande else 48.0))
		_cache[chave] = ImageTexture.create_from_image(img)
	return _cache[chave]


static func svg(d: Dictionary, grande: bool) -> String:
	var c := UIKit.COVER_COLORS
	var fora: bool = d.estado == FORA
	var lab := UIKit.lab_color(d.lab)
	var faixa := lab.lerp(c.off, 0.5) if fora else lab
	# Cor de lab é escura, para se ler no papel; sobre o céu ela sobe um pouco.
	var solo := lab.lerp(c.off, 0.6) if fora else lab.lerp(Color.WHITE, clampf(0.45 - lab.get_luminance(), 0.1, 0.35))
	var larg := 52.0 if grande else 48.0
	var alt := 60.0 if grande else 48.0
	var faixa_y := 44.0 if grande else 42.0
	var x := larg / 2.0
	var y := faixa_y / 2.0
	var decadas := clampf(log(float(d.params_b) / 0.1) / log(10.0), 0.0, 4.0)
	var b := "<clipPath id='capa'><rect width='%s' height='%s' rx='%s'/></clipPath><g clip-path='url(#capa)'>" % [larg, alt, 5 if grande else 6]
	b += "<rect width='%s' height='%s' fill='%s'/>" % [larg, alt, _hex(c.sky)]
	if grande:
		b += _estrelas(d.nome, larg, faixa_y)
	b += "<rect y='%s' width='%s' height='%s' fill='%s'/>" % [faixa_y, larg, alt - faixa_y, _hex(faixa)]
	if d.moe:
		var k := 0.62 + decadas * 0.1
		var orbita := 16.5 * k
		b += _aro(x, y, orbita, c.star, 0.8, "opacity='0.35'")
		if d.estado == NA_API:
			b += _circulo(x, y, 10.0 * k, c.light)
		elif d.estado == PRONTO:
			b += _aro(x, y, 10.5 * k, c.star, 1.4, "stroke-dasharray='3 2'")
		b += _mundo(d, x, y, 7.8 * k, solo)
		for i in 8:
			var a := i * TAU / 8.0
			var acesa: bool = i in [0, 3, 5] and d.estado != TREINO and not fora
			b += _circulo(x + orbita * sin(a), y - orbita * cos(a), 3.6 * k, c.light if acesa else solo.darkened(0.35))
	else:
		var r := 7.6 + decadas * 2.5
		if d.estado == NA_API:
			b += _circulo(x, y, r + 2.4, c.light)
		elif d.estado == PRONTO:
			b += _aro(x, y, r + 2.6, c.star, 1.6, "stroke-dasharray='4 3'")
		b += _mundo(d, x, y, r, solo)
	return "<svg xmlns='http://www.w3.org/2000/svg' width='%s' height='%s' viewBox='0 0 %s %s'>%s</g></svg>" % [larg, alt, larg, alt, b]


static func _mundo(d: Dictionary, x: float, y: float, r: float, solo: Color) -> String:
	var c := UIKit.COVER_COLORS
	var claro := solo.lerp(Color.WHITE, 0.4)
	var s := "<clipPath id='mundo'>%s</clipPath><g clip-path='url(#mundo)'>" % _circulo(x, y, r, solo)
	s += _circulo(x, y, r, solo) + _superficie(d.lab, x, y, r, claro, solo.darkened(0.32))
	if d.estado == TREINO:
		# A fase é o progresso: a sombra sai de cima do planeta até o fim do treino.
		var p := snappedf(float(d.progresso), 1.0 / PASSOS_DE_TREINO)
		s += "<circle cx='%.2f' cy='%.2f' r='%.2f' fill='%s' opacity='0.9'/>" % [x + r * (0.25 + 1.75 * p), y, r * 1.02, _hex(c.sky)]
	else:
		s += "<path d='M%.2f %.2fA%.2f %.2f 0 0 1 %.2f %.2fA%.2f %.2f 0 0 0 %.2f %.2fz' fill='#000000' opacity='0.22'/>" % [
			x + r * 0.49, y - r * 0.9, r * 1.02, r * 1.02, x + r * 0.24, y + r * 0.99, r * 1.5, r * 1.5, x + r * 0.49, y - r * 0.9]
	s += "</g>"
	if d.lab == "helix":
		# Metade da frente do anel; a de trás fica escondida pelo planeta.
		s += "<path d='M%.2f 0A%.2f %.2f 0 0 1 %.2f 0' transform='translate(%.2f %.2f) rotate(-18)' fill='none' stroke='%s' stroke-width='2' stroke-linecap='round'/>" % [
			r * 1.45, r * 1.45, r * 0.38, -r * 1.45, x, y, _hex(claro)]
	return s


## Um relevo por lab: quem não distingue as cores ainda separa os labs.
static func _superficie(lab: String, x: float, y: float, r: float, claro: Color, escuro: Color) -> String:
	match lab:
		"helix":
			return ""
		"vanta":
			return _circulo(x - r * 0.35, y - r * 0.3, r * 0.28, escuro) + _circulo(x + r * 0.35, y + r * 0.05, r * 0.2, escuro) + _circulo(x - r * 0.15, y + r * 0.5, r * 0.22, escuro)
		"meridian":
			return "<path d='M%.2f %.2fq%.2f %.2f %.2f %.2fq%.2f %.2f %.2f %.2fq%.2f %.2f %.2f %.2fz' fill='%s'/>" % [x - r, y - r * 0.2,
				r * 0.6, -r * 0.8, r * 1.1, -r * 0.3, r * 0.4, r * 0.5, -r * 0.3, r * 0.9, -r * 0.6, r * 0.3, -r * 0.8, -r * 0.2, _hex(claro)]
		"kairo":
			return "<path d='M%.2f %.2fL%.2f %.2f' stroke='%s' stroke-width='%.2f'/>" % [x - r, y + r * 0.5, x + r, y - r * 0.5, _hex(claro), r * 0.35]
		"aegis":
			return _circulo(x, y - r, r * 0.55, Color.WHITE) + _circulo(x, y + r, r * 0.45, Color.WHITE)
		"sable":
			return "<rect x='%.2f' y='%.2f' width='%.2f' height='%.2f' fill='%s'/>" % [x - r, y - r, r, r * 2.0, _hex(claro)]
	var s := ""
	for f in [-0.45, 0.35]:
		s += "<rect x='%.2f' y='%.2f' width='%.2f' height='%.2f' fill='%s'/>" % [x - r, y + r * (f - 0.13), r * 2.0, r * 0.26, _hex(claro)]
	return s


## Céu próprio de cada modelo. O sorteio sai do nome, fora dos streams da partida.
static func _estrelas(nome: String, larg: float, alt: float) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(nome)
	var s := "<g opacity='0.7'>"
	for i in 14:
		s += _circulo(rng.randf_range(2, larg - 2), rng.randf_range(2, alt - 2), rng.randf_range(0.4, 0.9), UIKit.COVER_COLORS.star)
	return s + "</g>"


static func _circulo(x: float, y: float, r: float, cor: Color) -> String:
	return "<circle cx='%.2f' cy='%.2f' r='%.2f' fill='%s'/>" % [x, y, r, _hex(cor)]


static func _aro(x: float, y: float, r: float, cor: Color, grossura: float, extra: String = "") -> String:
	return "<circle cx='%.2f' cy='%.2f' r='%.2f' fill='none' stroke='%s' stroke-width='%s' %s/>" % [x, y, r, _hex(cor), grossura, extra]


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)
