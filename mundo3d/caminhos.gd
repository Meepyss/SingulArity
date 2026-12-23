class_name Caminhos
extends RefCounted
## Por onde dá para andar no escritório. A sombra de cada peça no chão sai da
## própria malha do Blender: peça nova já nasce como obstáculo, sem tabela à parte.
## As células têm 1/6 m, porque na grade de construir (1 m) uma mesa e a cadeira
## dela não cabem com o vão que sobra entre as duas.

const POR_METRO := 6
const LADO := 1.0 / POR_METRO
## Quanto custa andar perto de uma peça: [até que distância dela, vezes mais caro].
## Atravessar é o último recurso, para ninguém ficar preso se o jogador fechar a
## passagem; parede custa ainda mais, para ninguém fugir da porta.
const FAIXAS := [[0.1, 1000.0], [0.18, 15.0], [0.36, 3.0]]
const ATRAVESSAR := 1000.0
const PAREDE := 10000.0
const COLADO := 3.0       # daqui para baixo a pessoa cabe de frente
const ALTURA := [0.12, 1.5]  # abaixo disso é tapete; acima, passa por cima da cabeça
const PASSO_SOMBRA := 0.05
const ALCANCE := 1.3      # até onde procurar um lugar de pé em volta de um assento
const CALCADA := 2        # metros de frente do prédio que entram no mapa

static var _sombras := {}   # peça -> [Vector2] pontos que ela ocupa no chão
static var _carimbos := {}  # peça e encaixe na grade -> {célula: custo}
static var _volta := []     # células em volta, da mais perto para a mais longe
static var _feito: Caminhos
static var _chave := 0

var _grade := AStarGrid2D.new()
var _porta := Vector3.ZERO
var _chega := {}            # lugar -> dá para vir da porta sem atravessar nada


## Mapa das peças já postas na planta. Só refaz se alguma mudou de lugar.
## Em `fechadas`, as células que ainda não são do lab, ninguém entra.
static func de(pecas: Dictionary, escritorio: Rect2, porta: Vector3, fechadas: Array = []) -> Caminhos:
	var ondes := {}
	for nome in pecas:
		ondes[nome] = pecas[nome].onde
	var chave := hash([ondes, escritorio, fechadas])
	if _feito == null or chave != _chave:
		_feito = Caminhos.new()
		_feito._porta = porta
		_feito._montar(ondes, escritorio)
		for c in fechadas:
			_feito._grade.fill_weight_scale_region(Rect2i(c * POR_METRO, Vector2i.ONE * POR_METRO), PAREDE)
		_chave = chave
	return _feito


func _montar(ondes: Dictionary, escritorio: Rect2) -> void:
	_grade.region = Rect2i(0, 0, int(escritorio.size.x) * POR_METRO, (int(escritorio.size.y) + CALCADA) * POR_METRO)
	_grade.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grade.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grade.update()
	var perto := Rect2(Vector2.ZERO, escritorio.size + Vector2(0, CALCADA)).grow(2.0)
	for nome in ondes:
		if nome.begins_with("piso_") or nome.begins_with("chao_"):
			continue
		for t: Transform3D in ondes[nome]:
			# O emblema em cima da base ou do letreiro não toca o chão.
			if t.origin.y > ALTURA[0] or not perto.has_point(Vector2(t.origin.x, t.origin.z)):
				continue
			var c := celula(t.origin)
			var carimbo := _carimbo(nome, t, c)
			for d in carimbo:
				if _grade.region.has_point(c + d) and carimbo[d] > _grade.get_point_weight_scale(c + d):
					_grade.set_point_weight_scale(c + d, carimbo[d])


## Custo das células em volta de uma peça, contadas a partir da célula da origem dela.
static func _carimbo(nome: String, t: Transform3D, c: Vector2i) -> Dictionary:
	var encaixe := Vector2(t.origin.x, t.origin.z) - Vector2(c) * LADO
	var chave := [nome, encaixe.snappedf(0.01), t.basis.x.snappedf(0.01), t.basis.z.snappedf(0.01)]
	if not _carimbos.has(chave):
		var distancias := {}
		var alcance := ceili(FAIXAS[-1][0] / LADO)
		for ponto in _sombra(nome):
			var v := t.basis * Vector3(ponto.x, 0, ponto.y)
			var p := encaixe + Vector2(v.x, v.z)
			var meio := Vector2i((p / LADO).floor())
			for x in range(meio.x - alcance, meio.x + alcance + 1):
				for z in range(meio.y - alcance, meio.y + alcance + 1):
					var d := (Vector2(x + 0.5, z + 0.5) * LADO).distance_to(p)
					if d < distancias.get(Vector2i(x, z), FAIXAS[-1][0]):
						distancias[Vector2i(x, z)] = d
		var parede := nome.begins_with("parede") or nome.begins_with("coluna") or nome.begins_with("divisoria")
		for d in distancias:
			var custo: float = FAIXAS.filter(func(f): return distancias[d] < f[0])[0][1]
			distancias[d] = PAREDE if parede and custo == ATRAVESSAR else custo
		_carimbos[chave] = distancias
	return _carimbos[chave]


static func _sombra(nome: String) -> Array:
	if not _sombras.has(nome):
		var pontos := {}
		var faces := Pecas.malha(nome).get_faces()
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			if maxf(a.y, maxf(b.y, c.y)) < ALTURA[0] or minf(a.y, minf(b.y, c.y)) > ALTURA[1]:
				continue
			var n := maxi(1, ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / PASSO_SOMBRA))
			for j in n + 1:
				for k in n + 1 - j:
					var p := a + (b - a) * j / n + (c - a) * k / n
					if p.y >= ALTURA[0] and p.y <= ALTURA[1]:
						pontos[Vector2i(roundi(p.x / PASSO_SOMBRA), roundi(p.z / PASSO_SOMBRA))] = true
		_sombras[nome] = pontos.keys().map(func(p): return Vector2(p) * PASSO_SOMBRA)
	return _sombras[nome]


static func celula(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x * POR_METRO), floori(p.z * POR_METRO))


static func _centro(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * LADO, 0.01, (c.y + 0.5) * LADO)


func _custo(c: Vector2i) -> float:
	return _grade.get_point_weight_scale(c) if _grade.region.has_point(c) else PAREDE


## Uma pessoa cabe em pé aqui?
func livre(p: Vector3) -> bool:
	return _custo(celula(p)) <= COLADO


## Tem móvel ou parede aqui?
func tapado(p: Vector3) -> bool:
	return _custo(celula(p)) >= ATRAVESSAR and _grade.region.has_point(celula(p))


## Dá para ir reto de um ponto ao outro sem atravessar nada?
func desimpedido(a: Vector3, b: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / LADO * 2.0)
	for i in n + 1:
		if tapado(a.lerp(b, float(i) / maxi(n, 1))):
			return false
	return true


## Dá para vir da porta até aqui sem atravessar nada?
func chega(p: Vector3) -> bool:
	if not _chega.has(p):
		_chega[p] = Array(_celulas(_porta, acesso(p, _porta))).all(func(c): return _custo(c) < ATRAVESSAR)
	return _chega[p]


func _celulas(a: Vector3, b: Vector3) -> Array:
	return _grade.get_id_path(celula(a), celula(b))


## O próprio ponto, se dá para ficar em pé nele. Se é um assento, o lugar livre mais
## perto, de onde a pessoa se senta; entre dois iguais, o do lado do `rumo`.
func acesso(p: Vector3, rumo: Vector3) -> Vector3:
	if livre(p):
		return p
	if _volta.is_empty():
		var n := ceili(ALCANCE / LADO)
		for x in range(-n, n + 1):
			for z in range(-n, n + 1):
				_volta.append(Vector2i(x, z))
		_volta = _volta.filter(func(d): return d.length() * LADO <= ALCANCE)
		_volta.sort_custom(func(a, b): return a.length_squared() < b.length_squared())
	var c := celula(p)
	var melhor := p
	var nota := INF
	for d in _volta:
		if d.length() * LADO > nota + LADO:
			break
		if _custo(c + d) < ATRAVESSAR:
			var aqui := _centro(c + d)
			var n := aqui.distance_to(p) + 0.03 * aqui.distance_to(rumo) + (0.0 if _custo(c + d) <= COLADO else 0.15)
			if n < nota:
				nota = n
				melhor = aqui
	return melhor


## Pontos de `de` até `ate`, sem atravessar nada enquanto houver por onde passar.
## `desvio` afasta cada pessoa da linha das outras onde há espaço para isso.
func rota(de: Vector3, ate: Vector3, desvio: Vector3 = Vector3.ZERO) -> Array:
	var a := acesso(de, ate)
	var b := acesso(ate, de)
	var celulas := _celulas(a, b)
	# Só as quinas: quem anda em linha reta não precisa de um ponto por célula.
	var quinas := [a]
	for i in range(1, celulas.size() - 1):
		if celulas[i] - celulas[i - 1] != celulas[i + 1] - celulas[i]:
			quinas.append(_centro(celulas[i]))
	quinas.append(b)
	var r := [a]
	var i := 0
	while i < quinas.size() - 1:
		var j := i + 1
		while j + 1 < quinas.size() and _reta(quinas[i], quinas[j + 1]):
			j += 1
		var ponto: Vector3 = quinas[j]
		if j < quinas.size() - 1 and _reta(r[-1], ponto + desvio, COLADO) and _reta(ponto + desvio, quinas[j + 1], COLADO):
			ponto += desvio
		r.append(ponto)
		i = j
	if a == de:
		r.pop_front()
	if b != ate:
		r.append(ate)
	return r


## Dá para ir reto de um ponto ao outro com folga dos dois lados?
func _reta(a: Vector3, b: Vector3, custo: float = 1.0) -> bool:
	var n := ceili(a.distance_to(b) / LADO * 2.0)
	for i in n + 1:
		if _custo(celula(a.lerp(b, float(i) / maxi(n, 1)))) > custo:
			return false
	return true
