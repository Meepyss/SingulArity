class_name Logo3D
extends RefCounted
## A logo do jogador em 3D, para o letreiro e a escultura. É a única peça do
## mundo que não vem do Blender: ela só existe depois que o jogador a desenha.
## Segue as regras das outras (ver docs/guia-visual.md): cor chapada, chanfro de
## um segmento com a normal das faces grandes, uma malha e o material comum.
##
## Cabe em 1 x 1 m, em pé, com a base em y = 0, e se vê dos dois lados. Atrás, a
## forma é a mesma vista pelo avesso e só o símbolo é virado para se ler certo.

const PECA := "logo"
## Medidas em unidades da grade de 48 da logo.
const CORPO := 3.4       # do centro à face
const RELEVO := 1.5      # quanto borda e símbolo saltam da face
const CHANFRO := 0.7
const CURVA := 5         # segmentos por vértice de curva
const LETRA := 24.0      # altura da inicial do nome, antes da escala escolhida
## Acima deste ângulo a quina é viva, como no script do Blender.
const QUINA := 50.0
const MIOLO := 1e-3

static var _feita := ""
static var _malha: ArrayMesh


## Deixa pronta a malha da logo de agora. Só refaz quando ela muda. Quem põe a
## peça numa planta chama antes (PlantaCampus).
static func preparar(sim: Simulation) -> String:
	var logo := LogoSystem.logo_of(sim, "player")
	var letra := sim.state.company_name.strip_edges().left(1).to_upper()
	var chave := "%s%s" % [letra if logo.symbol == "inicial" else "", logo]
	if chave != _feita:
		_feita = chave
		_malha = montar(sim.data, logo, letra)
	return PECA


static func malha() -> ArrayMesh:
	return _malha


static func montar(data: DataRegistry, logo: Dictionary, letra: String) -> ArrayMesh:
	var cores := LogoSystem.colors(data, logo, UIKit.lab_color("player"))
	var forma := contornos(_achatar(LogoSystem.parts_of(data, logo, "shape")))
	var m := _Malha.new()
	# A borda é uma lista de larguras, de fora para dentro, trocando de cor.
	var larguras: Array = LogoSystem.option(data, "border", logo.border).widths
	var corpo := forma
	for i in larguras.size():
		if i % 2 == 1:
			continue
		var fora: float = larguras[0] - larguras[i]
		var dentro: float = larguras[0] - (larguras[i + 1] if i + 1 < larguras.size() else 0.0)
		var aro := _encolher(forma, fora) + _virar(_encolher(forma, dentro))
		m.saltar(aro, 0.0, CORPO + RELEVO, cores.ink)
		if i == 0:
			corpo = _encolher(forma, dentro - 0.4)  # entra um pouco no aro, sem fresta
	var padrao: Array = LogoSystem.option(data, "pattern", logo.pattern).points
	m.saltar(corpo, 0.0, CORPO, cores.color, _recortar(_achatar(padrao), corpo), cores.detail)
	var simbolo := _achatar(LogoSystem.parts_of(data, logo, "symbol"))
	if logo.symbol == "inicial":
		simbolo = _letra(letra)
	var lugar := LogoLab.posicao_do_simbolo(data, logo)
	simbolo = contornos(simbolo.map(func(p): return lugar * p))
	# O símbolo que sai da forma também fica pelo avesso: virado, as duas metades
	# não se encontrariam e o objeto ficaria aberto.
	if _cabe(simbolo, corpo):
		m.virado = m.pos.size()
	m.saltar(simbolo, 0.0, CORPO + RELEVO, cores.ink)
	return m.fechar()


# --- Contornos no plano ------------------------------------------------------------

## Vértices do editor viram polígonos; as curvas, segmentos.
static func _achatar(partes: Array) -> Array:
	var r := []
	for parte in partes:
		var p := PackedVector2Array()
		var n: int = parte.size()
		for i in n:
			var v := Vector2(parte[i][0], parte[i][1])
			if parte[i][2] <= 0.5:
				p.append(v)
				continue
			var antes: Array = parte[i - 1]
			var depois: Array = parte[(i + 1) % n]
			var a := (Vector2(antes[0], antes[1]) + v) / 2.0
			var b := (v + Vector2(depois[0], depois[1])) / 2.0
			for k in CURVA + 1:
				var t := float(k) / CURVA
				p.append(a.lerp(v, t).lerp(v.lerp(b, t), t))
		r.append(_limpo(p))
	return r.filter(func(p): return p.size() >= 3)


## Tira pontos repetidos e os que estão no meio de uma reta.
static func _limpo(p: PackedVector2Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	for v in p:
		if r.is_empty() or r[-1].distance_to(v) > 0.02:
			r.append(v)
	while r.size() > 1 and r[0].distance_to(r[-1]) <= 0.02:
		r.remove_at(r.size() - 1)
	var i := 0
	while r.size() > 3 and i < r.size():
		var a := r[i - 1]
		var b := r[(i + 1) % r.size()]
		if absf((r[i] - a).cross(b - a)) < 0.004 * a.distance_to(b) and (r[i] - a).dot(b - r[i]) > 0.0:
			r.remove_at(i)
		else:
			i += 1
	return r


static func _dentro(partes: Array, caixas: Array, p: Vector2) -> bool:
	var sim := false
	for i in partes.size():
		if caixas[i].has_point(p) and Geometry2D.is_point_in_polygon(p, partes[i]):
			sim = not sim
	return sim


static func _caixa(p: PackedVector2Array) -> Rect2:
	var r := Rect2(p[0], Vector2.ZERO)
	for v in p:
		r = r.expand(v)
	return r


## Contornos que não se cruzam, com o lado de dentro sempre do mesmo lado. Parte
## dentro de parte é furo, como no desenho 2D; o jogador pode cruzar linhas.
static func contornos(partes: Array) -> Array:
	var caixas := partes.map(func(p): return _caixa(p).grow(0.01))
	# 1. Todas as arestas, cortadas onde uma cruza outra. A grade de baldes evita
	# comparar cada aresta com todas as outras.
	var arestas := []
	var baldes := {}
	for p in partes:
		for i in p.size():
			var a: Vector2 = p[i]
			var b: Vector2 = p[(i + 1) % p.size()]
			var id := arestas.size()
			arestas.append([a, b, [a, b]])
			var de := Vector2i((a.min(b) / 4.0).floor())
			var ate := Vector2i((a.max(b) / 4.0).floor())
			for x in range(de.x, ate.x + 1):
				for y in range(de.y, ate.y + 1):
					baldes.get_or_add(Vector2i(x, y), []).append(id)
	var vistos := {}
	for lista in baldes.values():
		for i in lista.size():
			for j in i:
				var par := Vector2i(lista[j], lista[i])
				if vistos.has(par):
					continue
				vistos[par] = true
				var e: Array = arestas[par.x]
				var f: Array = arestas[par.y]
				var x = Geometry2D.segment_intersects_segment(e[0], e[1], f[0], f[1])
				if x != null:
					e[2].append(x)
					f[2].append(x)
				for v in [f[0], f[1]]:
					if Geometry2D.get_closest_point_to_segment(v, e[0], e[1]).distance_to(v) < MIOLO:
						e[2].append(v)
				for v in [e[0], e[1]]:
					if Geometry2D.get_closest_point_to_segment(v, f[0], f[1]).distance_to(v) < MIOLO:
						f[2].append(v)
	# 2. Fica só o que separa dentro de fora, virado para o mesmo lado.
	var saidas := {}
	var pontos := {}
	for e in arestas:
		var a: Vector2 = e[0]
		e[2].sort_custom(func(p, q): return a.distance_squared_to(p) < a.distance_squared_to(q))
		for i in e[2].size() - 1:
			var p: Vector2 = e[2][i]
			var q: Vector2 = e[2][i + 1]
			var kp := Vector2i((p * 200.0).round())
			var kq := Vector2i((q * 200.0).round())
			if kp == kq:
				continue
			var lado := (q - p).orthogonal().normalized() * 0.01
			var meio := (p + q) / 2.0
			var de_um := _dentro(partes, caixas, meio + lado)
			if de_um == _dentro(partes, caixas, meio - lado):
				continue
			if not de_um:
				var troca := kp
				kp = kq
				kq = troca
				var t := p
				p = q
				q = t
			pontos[kp] = p
			pontos[kq] = q
			var daqui: Array = saidas.get_or_add(kp, [])
			if not kq in daqui:
				daqui.append(kq)
	# 3. Emenda as arestas em voltas. Num cruzamento, segue pela saída que mais
	# vira para dentro, e as voltas se tocam sem se cruzar.
	var r := []
	for inicio in saidas:
		while not saidas[inicio].is_empty():
			var volta := PackedVector2Array([pontos[inicio]])
			var anterior: Vector2i = inicio
			var atual: Vector2i = saidas[inicio].pop_back()
			while atual != inicio and saidas.has(atual) and not saidas[atual].is_empty():
				volta.append(pontos[atual])
				var vindo: Vector2 = pontos[atual] - pontos[anterior]
				var opcoes: Array = saidas[atual]
				var melhor := 0
				for k in range(1, opcoes.size()):
					if vindo.angle_to(pontos[opcoes[k]] - pontos[atual]) < vindo.angle_to(pontos[opcoes[melhor]] - pontos[atual]):
						melhor = k
				anterior = atual
				atual = opcoes.pop_at(melhor)
			volta = _limpo(volta)
			if volta.size() >= 3 and absf(_area(volta)) > 0.05:
				r.append(volta)
	return r


static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return s / 2.0


static func _virar(voltas: Array) -> Array:
	return voltas.map(func(v):
		var r: PackedVector2Array = v.duplicate()
		r.reverse()
		return r)


## Os mesmos contornos, `quanto` mais para dentro. Pode sumir com o que é fino.
static func _encolher(voltas: Array, quanto: float) -> Array:
	if quanto <= 0.0:
		return voltas
	var r := []
	for v in voltas:
		# Furo cresce, contorno de fora encolhe.
		var fora := _area(v) < 0.0
		for p in Geometry2D.offset_polygon(v, -quanto if fora else quanto, Geometry2D.JOIN_MITER):
			p = _limpo(p)
			if p.size() < 3:
				continue
			if (_area(p) < 0.0) != fora:
				p.reverse()
			r.append(p)
	return r


static func _recortar(partes: Array, voltas: Array) -> Array:
	var r := []
	for p in partes:
		for v in voltas:
			if _area(v) < 0.0:
				r.append_array(Geometry2D.intersect_polygons(p, v))
	return r


## Se as voltas ficam dentro do corpo, tanto de frente quanto viradas.
static func _cabe(voltas: Array, corpo: Array) -> bool:
	for v in voltas:
		for p in v:
			for x in [p.x, 48.0 - p.x]:
				var dentro := false
				for c in corpo:
					if Geometry2D.is_point_in_polygon(Vector2(x, p.y), c):
						dentro = not dentro
				if not dentro:
					return false
	return true


## Contorno da inicial do nome, na fonte dos títulos, centrado no zero.
static func _letra(letra: String) -> Array:
	var ts := TextServerManager.get_primary_interface()
	var tamanho := 64
	for fonte in UIKit.heading_font.get_rids():
		var glifo := ts.font_get_glyph_index(fonte, tamanho, letra.unicode_at(0) if letra != "" else 63, 0)
		var d := ts.font_get_glyph_contours(fonte, tamanho, glifo)
		if d.is_empty() or d.points.is_empty():
			continue
		var partes := []
		var de := 0
		for fim in d.contours:
			partes.append(_curvas_da_fonte(d.points.slice(de, fim + 1)))
			de = fim + 1
		var caixa := _caixa(partes[0])
		for p in partes:
			caixa = caixa.merge(_caixa(p))
		var t := Transform2D(0.0, Vector2.ONE * LETRA / tamanho, 0.0, Vector2.ZERO)
		return partes.map(func(p): return _limpo(t * (Transform2D(0.0, -caixa.get_center()) * p)))
	return []


## Pontos TrueType: z = 1 está na curva, z = 0 é o controle entre dois vizinhos.
static func _curvas_da_fonte(pts: PackedVector3Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var v := Vector2(pts[i].x, pts[i].y)
		if int(pts[i].z) == TextServer.CONTOUR_CURVE_TAG_ON:
			r.append(v)
			continue
		var a := Vector2(pts[i - 1].x, pts[i - 1].y)
		var b := Vector2(pts[(i + 1) % n].x, pts[(i + 1) % n].y)
		if int(pts[i - 1].z) != TextServer.CONTOUR_CURVE_TAG_ON:
			a = (a + v) / 2.0
		if int(pts[(i + 1) % n].z) != TextServer.CONTOUR_CURVE_TAG_ON:
			b = (b + v) / 2.0
		for k in CURVA + 1:
			var t := float(k) / CURVA
			r.append(a.lerp(v, t).lerp(v.lerp(b, t), t))
	return r


# --- Malha -------------------------------------------------------------------------

class _Malha:
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var cor := PackedColorArray()
	## Daqui em diante a cópia de trás é virada, e não pelo avesso.
	var virado := 1 << 30

	## Sobe um contorno até `z`: paredes, chanfro e face. `recorte` pinta parte da face.
	func saltar(voltas: Array, z0: float, z: float, tinta: Color, recorte: Array = [], outra: Color = Color.BLACK) -> void:
		var topo := []
		for v in voltas:
			var chanfro := CHANFRO
			var dentro := _para_dentro(v, chanfro)
			while dentro.is_empty() and chanfro > 0.1:
				chanfro *= 0.5
				dentro = _para_dentro(v, chanfro)
			if dentro.is_empty():
				chanfro = 0.0
				dentro = v
			topo.append(dentro)
			_lateral(v, dentro, z0, z - chanfro, z, tinta)
		_face(topo, z, tinta, recorte, outra)

	## O contorno com cada vértice andando para dentro, ou [] se ele se dobra.
	func _para_dentro(v: PackedVector2Array, quanto: float) -> PackedVector2Array:
		var r := PackedVector2Array()
		var n := v.size()
		for i in n:
			var a := _para_o_lado(v[i - 1], v[i])
			var b := _para_o_lado(v[i], v[(i + 1) % n])
			r.append(v[i] + (a + b) * quanto / maxf(1.0 + a.dot(b), 0.25))
		for i in n:
			if (r[(i + 1) % n] - r[i]).dot(v[(i + 1) % n] - v[i]) <= 0.0:
				return PackedVector2Array()
		return r

	## Direção de dentro para quem anda de a até b (ver contornos()).
	func _para_o_lado(a: Vector2, b: Vector2) -> Vector2:
		return (b - a).orthogonal().normalized()

	func _lateral(v: PackedVector2Array, dentro: PackedVector2Array, z0: float, z1: float, z2: float, tinta: Color) -> void:
		var n := v.size()
		var liso := cos(deg_to_rad(QUINA))
		for i in n:
			var j := (i + 1) % n
			var meu := -_para_o_lado(v[i], v[j])
			var antes := -_para_o_lado(v[i - 1], v[i])
			var depois := -_para_o_lado(v[j], v[(j + 1) % n])
			var ni := (meu + antes).normalized() if meu.dot(antes) > liso else meu
			var nj := (meu + depois).normalized() if meu.dot(depois) > liso else meu
			var a := Vector3(ni.x, ni.y, 0)
			var b := Vector3(nj.x, nj.y, 0)
			var frente := Vector3(0, 0, 1)
			_quadro([_p(v[i], z0), _p(v[j], z0), _p(v[j], z1), _p(v[i], z1)], [a, b, b, a], tinta)
			if z2 > z1:
				_quadro([_p(v[i], z1), _p(v[j], z1), _p(dentro[j], z2), _p(dentro[i], z2)], [a, b, frente, frente], tinta)

	func _p(v: Vector2, z: float) -> Vector3:
		return Vector3(v.x, v.y, z)

	func _quadro(p: Array, n: Array, tinta: Color) -> void:
		for i in [0, 1, 2, 0, 2, 3]:
			_ponto(p[i], n[i], tinta)

	func _ponto(p: Vector3, n: Vector3, tinta: Color) -> void:
		pos.append(p)
		nor.append(n)
		cor.append(tinta)

	## Face em fatias entre as alturas dos vértices. Aguenta furo, ponta e cruzamento,
	## que a triangulação comum recusa.
	func _face(voltas: Array, z: float, tinta: Color, recorte: Array, outra: Color) -> void:
		var linhas := []
		var alturas := {}
		for grupo in [[voltas, 0], [recorte, 1]]:
			for v in grupo[0]:
				for i in v.size():
					var a: Vector2 = v[i]
					var b: Vector2 = v[(i + 1) % v.size()]
					alturas[snappedf(a.y, 0.001)] = true
					if absf(a.y - b.y) > 0.0005:
						linhas.append([a, b, grupo[1]] if a.y < b.y else [b, a, grupo[1]])
		var ys := alturas.keys()
		ys.sort()
		linhas.sort_custom(func(p, q): return p[0].y < q[0].y)
		# Trapézio entre as mesmas duas linhas continua de uma fatia para a outra.
		var abertos := {}
		for k in ys.size() - 1:
			var meio: float = (ys[k] + ys[k + 1]) / 2.0
			var fatia := []
			for i in linhas.size():
				if linhas[i][0].y >= meio:
					break
				if linhas[i][1].y > meio:
					fatia.append([_x(linhas[i], meio), i])
			fatia.sort_custom(func(p, q): return p[0] < q[0])
			var na_face := false
			var no_recorte := false
			var seguem := {}
			for i in fatia.size() - 1:
				if linhas[fatia[i][1]][2] == 0:
					na_face = not na_face
				else:
					no_recorte = not no_recorte
				if na_face and fatia[i + 1][0] - fatia[i][0] > 0.0005:
					var chave := Vector3i(fatia[i][1], fatia[i + 1][1], int(no_recorte))
					seguem[chave] = abertos.get(chave, ys[k])
			for chave in abertos:
				if not seguem.has(chave):
					_trapezio(linhas[chave.x], linhas[chave.y], abertos[chave], ys[k], z, outra if chave.z else tinta)
			abertos = seguem
		for chave in abertos:
			_trapezio(linhas[chave.x], linhas[chave.y], abertos[chave], ys[-1], z, outra if chave.z else tinta)

	func _trapezio(l: Array, d: Array, y0: float, y1: float, z: float, tinta: Color) -> void:
		var frente := Vector3(0, 0, 1)
		_quadro([Vector3(_x(l, y0), y0, z), Vector3(_x(l, y1), y1, z), Vector3(_x(d, y1), y1, z), Vector3(_x(d, y0), y0, z)],
			[frente, frente, frente, frente], tinta)

	func _x(l: Array, y: float) -> float:
		return lerpf(l[0].x, l[1].x, clampf((y - l[0].y) / (l[1].y - l[0].y), 0.0, 1.0))

	## Da grade para metros, com a cópia de costas.
	func fechar() -> ArrayMesh:
		var chao := -INF
		for p in pos:
			chao = maxf(chao, p.y)
		var n := pos.size()
		var vs := PackedVector3Array()
		var ns := PackedVector3Array()
		var uvs := PackedVector2Array()
		for lado in [1.0, -1.0]:
			for i in range(0, n, 3):
				var lx: float = lado if i >= virado else 1.0
				var tri := []
				for k in 3:
					var p := pos[i + k]
					tri.append(Vector3((p.x - 24.0) * lx, chao - p.y, p.z * lado) / 48.0)
				var normal := Vector3(nor[i].x * lx, -nor[i].y, nor[i].z * lado)
				# O Godot desenha o lado em que os vértices giram no sentido do relógio.
				var ordem := [0, 1, 2] if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(normal) < 0.0 else [0, 2, 1]
				# UV negativo é a própria cor, fora da paleta (cor_solta em peca.gdshader).
				var uv := Vector2(-1 - cor[i].r8 * 256 - cor[i].g8, cor[i].b8)
				for k in ordem:
					vs.append(tri[k])
					ns.append(Vector3(nor[i + k].x * lx, -nor[i + k].y, nor[i + k].z * lado))
					uvs.append(uv)
		var dados := []
		dados.resize(Mesh.ARRAY_MAX)
		dados[Mesh.ARRAY_VERTEX] = vs
		dados[Mesh.ARRAY_NORMAL] = ns
		dados[Mesh.ARRAY_TEX_UV] = uvs
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, dados)
		m.surface_set_material(0, load(Pecas.PASTA + "peca.tres"))
		return m
