class_name PlantaCampus
extends RefCounted
## Planta do campus: o que fica onde, calculado do estado da partida. Só lê a
## Simulation e devolve posições; quem desenha é o Campus.
##
## É o "modo automático" da Fase 4: o prédio cresce com a equipe e os racks
## enchem conforme o hardware comprado. Nada disto entra no save nem muda a
## regra do jogo. 1 unidade = 1 m; o escritório começa na origem.

const EQUIPES := ["research", "training", "product"]
const ZONAS := {"research": ["pesquisa", "Pesquisa"], "training": ["treino", "Modelos"], "product": ["produto", "Mercado"]}
const PASSO_X := 3.0      # distância entre mesas da mesma fileira
const PASSO_Z := 2.7      # distância entre fileiras
const ASSENTO := 0.72     # da mesa até a cadeira
const PASSAGEM := 1.4     # da mesa até a linha por onde se anda
const RECEPCAO := 3.6     # fundo da área sem mesas, na frente do prédio
const RUA := 2.4
const VAGA := 1.1         # distância entre pessoas em pé
## Vagas de rack por tipo de datacenter, em [colunas, fileiras]. O número é
## visual: a lotação (kW usados / kW do prédio) diz quantas vagas aparecem cheias.
const VAGAS_RACK := {"sala_servidores": [6, 2], "datacenter_pequeno": [9, 4], "campus": [14, 6]}


## Tudo o que o Campus precisa para desenhar:
##   pecas:   peça -> {onde: [Transform3D], dados: [Color]}
##   pessoas: id -> {lugar, giro, sentado, equipe, passagem, candidato, aviso,
##            posto (muda quando a pessoa troca de mesa, não quando o prédio cresce)}
##   zonas:   [{id, painel, area (Rect2 no chão), ancora}]
## `giro` é o ângulo da câmera em graus: as paredes viradas para ela ficam baixas.
## `lugares` (id -> {equipe, vaga}) é atualizado aqui, para ninguém trocar de
## mesa quando outra pessoa sai.
static func montar(sim: Simulation, giro: float = 45.0, lugares: Dictionary = {}) -> Dictionary:
	var p := {"pecas": {}, "pessoas": {}, "zonas": []}
	_escritorio(sim, p, giro, lugares)
	_nuvem(sim, p)
	_datacenters(sim, p, giro)
	_entorno(p)
	return p


# --- Escritório -------------------------------------------------------------------

static func colunas(pessoas: int) -> int:
	return clampi(ceili(sqrt(pessoas * 1.2)), 3, 10)


static func _escritorio(sim: Simulation, p: Dictionary, giro: float, lugares: Dictionary) -> void:
	var s := sim.state
	var cols := colunas(s.employees.size())
	var largura := int(cols * PASSO_X) + 3
	p.corredor = largura - 1.5
	_distribuir(s.employees, lugares)
	var linha := 0
	for equipe in EQUIPES:
		var gente := s.employees.filter(func(e): return e.team == equipe)
		var fim := 0
		for e in gente:
			fim = maxi(fim, int(lugares[e.id].vaga) + 1)
		var fileiras := maxi(1, ceili(float(fim) / cols))
		var ocupadas := {}
		for e in gente:
			ocupadas[int(lugares[e.id].vaga)] = e
		for vaga in fileiras * cols:
			_posto(sim, p, equipe, vaga, Vector2i(vaga % cols, linha + vaga / cols), ocupadas.get(vaga, {}))
		var z0 := _z(linha) - PASSO_Z / 2.0
		var area := Rect2(0, z0, largura, fileiras * PASSO_Z)
		p.zonas.append(_zona(ZONAS[equipe][0], ZONAS[equipe][1], area, _ancora_lateral(area, giro)))
		linha += fileiras
	# Recepção: quem está sem equipe e os candidatos do mês, em pé.
	var z_rec := _z(linha - 1) + PASSO_Z / 2.0 + 0.4
	var por_fila := maxi(1, floori((largura - 4.0) / VAGA))
	var soltos := s.employees.filter(func(e): return e.team == "")
	var filas := ceili(float(soltos.size()) / por_fila) + ceili(float(s.candidates.size()) / por_fila)
	var profundidade := ceili(z_rec + maxf(RECEPCAO, 1.2 + filas * VAGA))
	for i in soltos.size():
		_em_pe(sim, p, soltos[i], Vector3(1.4 + (i % por_fila) * VAGA, 0.01, z_rec + 0.6 + i / por_fila * VAGA), false)
	for i in s.candidates.size():
		_em_pe(sim, p, s.candidates[i], Vector3(1.4 + (i % por_fila) * VAGA, 0.01, profundidade - 0.9 - i / por_fila * VAGA), true)
	var recepcao := Rect2(0, z_rec, largura, profundidade - z_rec)
	p.zonas.append(_zona("equipe", "Pessoas", recepcao, _ancora_lateral(recepcao, giro)))
	p.porta = Vector3(p.corredor, 0.01, profundidade + 1.6)
	p.escritorio = Rect2(0, 0, largura, profundidade)
	_sala(p, p.escritorio, "piso_escritorio", giro, int(p.corredor - 0.5), true)
	if _na_frente(Vector2(0, 1), giro):
		_por(p, "quadro", Vector3(minf(largura / 2.0, 6.0), 0, 0))
	for v in [Vector3(0.6, 0, 0.5), Vector3(largura - 0.5, 0, 0.5), Vector3(0.6, 0, z_rec + 0.1)]:
		_por(p, "planta", v, v.x * 40.0 + v.z * 13.0)
	p.descanso = [Vector3(largura - 1.0, 0.01, 1.0), Vector3(1.2, 0.01, z_rec + 0.2), Vector3(minf(largura / 2.0, 6.0), 0.01, 0.75)]


static func _z(linha: int) -> float:
	return 2.4 + linha * PASSO_Z


## Quem já tem mesa fica nela; quem chega ou troca de equipe pega a primeira livre.
static func _distribuir(gente: Array, lugares: Dictionary) -> void:
	var equipe_de := {}
	var tamanho := {}
	for e in gente:
		equipe_de[e.id] = e.team
		tamanho[e.team] = int(tamanho.get(e.team, 0)) + 1
	var usadas := {}
	for id in lugares.keys():
		var l: Dictionary = lugares[id]
		# A segunda condição junta as pessoas de novo depois de muita saída.
		if equipe_de.get(id, "") != l.equipe or l.equipe == "" or int(l.vaga) >= int(tamanho[l.equipe]) + 6:
			lugares.erase(id)
		else:
			usadas["%s%d" % [l.equipe, l.vaga]] = true
	for e in gente:
		if e.team == "" or lugares.has(e.id):
			continue
		var vaga := 0
		while usadas.has("%s%d" % [e.team, vaga]):
			vaga += 1
		usadas["%s%d" % [e.team, vaga]] = true
		lugares[e.id] = {"equipe": e.team, "vaga": vaga}


static func _posto(sim: Simulation, p: Dictionary, equipe: String, vaga: int, celula: Vector2i, e: Dictionary) -> void:
	var pos := Vector3(1.9 + celula.x * PASSO_X, 0.01, _z(celula.y))
	# Fileiras alternadas ficam de costas uma para a outra e dividem a passagem.
	var lado := -1.0 if celula.y % 2 == 0 else 1.0
	var giro := 180.0 if lado < 0 else 0.0
	var luz := Pecas.Luz.APAGADA if e.is_empty() else Pecas.Luz.LIGADA
	_por(p, "mesa", pos, giro, Pecas.variacao(3, 0, 0, luz))
	var assento := pos + Vector3(0, 0, ASSENTO * lado)
	_por(p, "cadeira", assento, giro + 180.0)
	if not e.is_empty():
		p.pessoas[e.id] = {"lugar": assento, "giro": giro + 180.0, "sentado": true, "equipe": equipe,
			"passagem": pos.z + PASSAGEM * lado, "candidato": false, "aviso": aviso_de(sim, e), "posto": "%s%d" % [equipe, vaga]}


static func _em_pe(sim: Simulation, p: Dictionary, e: Dictionary, lugar: Vector3, candidato: bool) -> void:
	p.pessoas[e.id] = {"lugar": lugar, "giro": 20.0, "sentado": false, "equipe": "", "passagem": lugar.z,
		"candidato": candidato, "aviso": "" if candidato else aviso_de(sim, e), "posto": "candidato" if candidato else "livre"}


## Aviso sobre a cabeça: risco de pedir demissão ou gente parada.
static func aviso_de(sim: Simulation, e: Dictionary) -> String:
	if float(e.morale) < float(sim.cfg.people.morale_quit_threshold):
		return "aviso_grave"
	return "aviso_atencao" if e.team == "" else ""


# --- Compute ----------------------------------------------------------------------

## GPU alugada não mora no campus: aparece como o enlace que leva até ela.
static func _nuvem(sim: Simulation, p: Dictionary) -> void:
	if sim.state.clusters.is_empty():
		return
	var c := Vector3(p.escritorio.end.x + 5.5, 0, -5.0)
	_por(p, "antena", c, -30.0)
	p.zonas.append(_zona("nuvem", "Compute", Rect2(c.x - 1.5, c.z - 1.5, 3, 3), c + Vector3(0, 3.1, 0)))


static func _datacenters(sim: Simulation, p: Dictionary, giro: float) -> void:
	var x: float = p.escritorio.end.x + 3.0
	var capacidade := InfraSystem.power_capacity(sim)
	var lotacao := InfraSystem.power_used(sim) / capacidade if capacidade > 0.0 else 0.0
	var luz := Pecas.Luz.FALHA if IncidentSystem.is_offline(sim) else Pecas.Luz.LIGADA
	for dc in sim.state.datacenters:
		var vagas: Array = VAGAS_RACK.get(dc.tier, [6, 2])
		var area := Rect2(x, 0, int(vagas[0]) + 2, int(vagas[1]) * 2.6 + 1.0)
		area.size.y = ceilf(area.size.y)
		var centro := Vector3(area.get_center().x, 0, area.get_center().y)
		if InfraSystem.is_ready(sim, dc):
			_sala(p, area, "piso_datacenter", giro, -1, false)
			var total := int(vagas[0]) * int(vagas[1])
			for i in mini(total, ceili(total * lotacao)):
				_por(p, "rack", Vector3(x + 1.5 + i % int(vagas[0]), 0.01, 1.5 + i / int(vagas[0]) * 2.6), 0.0, Pecas.variacao(3, 0, 0, luz))
		else:
			_chao(p, "chao_obra", area, 0.005)
			_por(p, "guindaste", centro, 25.0)
		p.zonas.append(_zona("dc_" + str(dc.id), "Compute", area, Vector3(centro.x, 2.6, 0.0)))
		x = area.end.x + 2.0
	if sim.state.datacenters.is_empty():
		var livre := Rect2(x, 0, 8, 7)
		_chao(p, "chao_obra", livre, 0.005)
		_por(p, "placa_terreno", Vector3(x + 4, 0, 3.5), 45.0)
		p.zonas.append(_zona("terreno", "Compute", livre, Vector3(x + 4, 2.2, 3.5)))
		x = livre.end.x
	p.limites = Rect2(-0.5, -1.5, x + 1.0, maxf(p.escritorio.end.y, 8.0) + 2.5)


# --- Entorno ----------------------------------------------------------------------

static func _entorno(p: Dictionary) -> void:
	var tudo: Rect2 = p.limites
	_chao(p, "chao_gramado", tudo.grow(150.0), -0.04)
	var rua := Rect2(tudo.position.x - 150.0, p.escritorio.end.y + 1.2, tudo.size.x + 300.0, RUA)
	var travessa := Rect2(p.escritorio.end.x + 0.6, tudo.position.y - 150.0, 1.8, tudo.size.y + 300.0)
	var entrada := Rect2(p.corredor - 0.7, p.escritorio.end.y, 1.4, 1.3)
	_chao(p, "chao_caminho", rua, -0.02)
	_chao(p, "chao_caminho", travessa, -0.015)
	_chao(p, "chao_caminho", entrada, -0.01)
	var livres := [rua.grow(0.9), travessa.grow(0.9), p.escritorio.grow(1.6)]
	for z in p.zonas:
		livres.append(z.area.grow(1.6))
	# Grade com desvio fixo por posição: a árvore não pula quando o prédio cresce.
	var passo := 4.5
	var fora := tudo.grow(22.0)
	for i in range(floori(fora.position.x / passo), ceili(fora.end.x / passo)):
		for j in range(floori(fora.position.y / passo), ceili(fora.end.y / passo)):
			var h := hash(Vector2i(i, j))
			if h % 100 < 45:
				continue
			var ponto := Vector2(i * passo + (h / 100 % 100) / 40.0, j * passo + (h / 10000 % 100) / 40.0)
			if livres.all(func(r): return not r.has_point(ponto)):
				_por(p, "arvore", Vector3(ponto.x, 0, ponto.y), h % 360)


# --- Peças ------------------------------------------------------------------------

static func _zona(id: String, painel: String, area: Rect2, ancora: Vector3) -> Dictionary:
	return {"id": id, "painel": painel, "area": area, "ancora": ancora}


static func _por(p: Dictionary, nome: String, pos: Vector3, giro: float = 0.0, dados: Color = Pecas.variacao()) -> void:
	if not p.pecas.has(nome):
		p.pecas[nome] = {"onde": [], "dados": []}
	p.pecas[nome].onde.append(Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), pos))
	p.pecas[nome].dados.append(dados)


static func _chao(p: Dictionary, nome: String, area: Rect2, y: float) -> void:
	var c := area.get_center()
	_por(p, nome, Vector3(c.x, y, c.y))
	p.pecas[nome].onde[-1].basis = Basis.from_scale(Vector3(area.size.x, 1, area.size.y))


## A parede com esta normal (para dentro da sala) está do outro lado da câmera?
static func _na_frente(normal: Vector2, giro: float) -> bool:
	return normal.dot(Vector2(sin(deg_to_rad(giro)), cos(deg_to_rad(giro)))) > 0.0


## Etiqueta da área na parede que aparece à esquerda da tela.
static func _ancora_lateral(area: Rect2, giro: float) -> Vector3:
	var esquerda := Vector2(-cos(deg_to_rad(giro)), sin(deg_to_rad(giro)))
	return Vector3(area.position.x if esquerda.x < 0.0 else area.end.x, 1.4, area.get_center().y)


## Sala retangular: paredes altas no fundo; na frente, baixas ou nenhuma.
## `porta` é a coluna aberta na parede de z máximo (-1 = sem porta).
static func _sala(p: Dictionary, area: Rect2, piso: String, giro: float, porta: int, frente: bool) -> void:
	var larg := int(area.size.x)
	var prof := int(area.size.y)
	for x in larg:
		for z in prof:
			_por(p, piso, Vector3(area.position.x + x + 0.5, 0.01, area.position.y + z + 0.5))
	# [normal para dentro, origem, direção, módulos, giro da peça]
	var o := area.position
	var f := area.end
	for lado in [[Vector2(0, 1), Vector2(o.x, o.y - 0.1), Vector2(1, 0), larg, 0.0], [Vector2(0, -1), Vector2(o.x, f.y + 0.1), Vector2(1, 0), larg, 0.0],
			[Vector2(1, 0), Vector2(o.x - 0.1, o.y), Vector2(0, 1), prof, 90.0], [Vector2(-1, 0), Vector2(f.x + 0.1, o.y), Vector2(0, 1), prof, 90.0]]:
		var alta := _na_frente(lado[0], giro)
		if not alta and not frente:
			continue
		for i in int(lado[3]):
			if lado[0] == Vector2(0, -1) and i == porta:
				continue
			var nome := "parede_baixa"
			if alta:
				nome = "parede_janela" if frente and i % 3 != 0 and i < int(lado[3]) - 1 else "parede"
			var c: Vector2 = lado[1] + lado[2] * (i + 0.5)
			_por(p, nome, Vector3(c.x, 0, c.y), lado[4])
	for canto in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var alta := _na_frente(Vector2(-canto.x, 0), giro) or _na_frente(Vector2(0, -canto.y), giro)
		if alta or frente:
			_por(p, "coluna" if alta else "coluna_baixa", Vector3((o.x if canto.x < 0 else f.x) + canto.x * 0.1, 0, (o.y if canto.y < 0 else f.y) + canto.y * 0.1))
