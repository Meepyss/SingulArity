class_name PlantaCampus
extends RefCounted
## Planta do campus: o que fica onde, calculado do estado da partida. Só lê a
## Simulation e devolve posições; quem desenha é o Campus.
##
## O escritório vem de `state.campus` (ver CampusSystem): prédio, móveis e marca
## que o jogador escolheu. Datacenters ainda se montam sozinhos, conforme o
## hardware comprado. 1 unidade = 1 m; o escritório começa na origem, e a célula
## (x, z) do grid vai de x a x+1 e de z a z+1.
##
## Os lugares fora do campus (ver SiteSystem) usam a mesma planta, sem escritório nem
## gente: só os prédios de lá e a paisagem de `CENAS`.

const ZONAS := {"research": ["pesquisa", "Pesquisa"], "training": ["treino", "Modelos"], "product": ["produto", "Produtos"], "safety": ["seguranca", "Pessoas"]}
const MESA_Z := -0.45     # do centro do espaço da mesa até o tampo
const ASSENTO_Z := 0.27   # do centro do espaço da mesa até a cadeira
const RUA := 2.4
const FUNDADOR := "fundador"  # chave da pessoa que o jogador criou
const CANTO_FUNDADOR := Vector2(2.4, 2.5)  # mesa do fundador, à esquerda da recepção
const VAGA := 1.1         # distância entre pessoas em pé
const ESQUINA := 12.0     # a que distância da porta quem vai embora some
## Como as pessoas usam cada peça: [posição, giro, sentado, gesto, come, prato],
## no espaço da peça, com a frente em z maior. Peça fora da lista: a pessoa para
## na frente dela e olha.
const USOS := {
	"copa": [[Vector3(-0.6, 0, 0.75), 180.0, false, Pecas.Gesto.CANECA, true, Vector3.INF], [Vector3(0, 0, 0.75), 180.0, false, Pecas.Gesto.CANECA, true, Vector3.INF],
		[Vector3(0.6, 0, 0.75), 180.0, false, Pecas.Gesto.CANECA, true, Vector3.INF]],
	"sofa": [[Vector3(-0.37, 0.04, 0.1), 0.0, true, Pecas.Gesto.COMER, true, Vector3(-0.37, 0.62, 0.38)], [Vector3(0.37, 0.04, 0.1), 0.0, true, Pecas.Gesto.COMER, true, Vector3(0.37, 0.62, 0.38)]],
	"pebolim": [[Vector3(-1.0, 0, 0.17), 90.0, false, Pecas.Gesto.JOGAR, false, Vector3.INF], [Vector3(1.0, 0, -0.17), -90.0, false, Pecas.Gesto.JOGAR, false, Vector3.INF]],
}
## Paisagem de cada lugar: chão, plantas espalhadas, peças grandes ao fundo e o que
## fica em fileira atrás dos prédios.
##   plantas/falha: o que se espalha, e quantas vagas em cada 100 ficam vazias
##   fundo: fileiras atrás dos prédios: {pecas, longe (m até a primeira), passo, vezes}
const CENAS := {
	"polo": {"chao": "chao_patio", "rua": "chao_caminho", "plantas": ["arvore"], "falha": 82,
		"fundo": [{"pecas": ["galpao", "galpao", "chamine"], "longe": 7.0, "passo": 10.5, "vezes": 2}]},
	"serra": {"chao": "chao_neve", "rua": "chao_caminho", "plantas": ["pinheiro"], "falha": 35,
		"fundo": [{"pecas": ["montanha"], "longe": 11.0, "passo": 10.0, "vezes": 2}]},
	"deserto": {"chao": "chao_areia", "rua": "chao_obra", "plantas": ["cacto"], "falha": 82,
		"fundo": [{"pecas": ["painel_solar"], "longe": 4.0, "passo": 4.0, "vezes": 3}, {"pecas": ["rocha"], "longe": 19.0, "passo": 9.0, "vezes": 1}]},
	"litoral": {"chao": "chao_areia", "rua": "chao_patio", "plantas": ["palmeira"], "falha": 62, "mar": 11.0,
		"fundo": [{"pecas": ["conteineres"], "longe": 5.5, "passo": 8.0, "vezes": 1}]},
}
const CADEIRAS_REUNIAO := 6
const ESCALA_ESCULTURA := 1.5
const ESCALA_LOGO := 1.25  # no letreiro; a logo é chata e precisa de mais altura para se ler


## Tudo o que o Campus precisa para desenhar:
##   pecas:   peça -> {onde: [Transform3D], dados: [Color]}
##   pessoas: id -> {lugar, giro, sentado, equipe, candidato, aviso,
##            posto (muda quando a pessoa troca de mesa)}
##   zonas:   [{id, painel, area (Rect2 no chão), ancora}]
##   moveis:  [{id, area (Rect2), pecas: [[peça, índice]]}], do escritório e dos datacenters
##   predios: [{id, area}] dos datacenters prontos, para a peça na mão achar a grade
##   grade:   GradeCampus do escritório, com móveis e paredes como obstáculo
##   salas:   [{id, area (Rect2i)}] fechadas pelo jogador
##   vagas:   [{lugar, giro, sentado, gesto, come, prato}] onde dá para usar um móvel;
##            `come` = serve para a refeição, `prato` = onde ela fica (INF = na mão)
## `giro` é o ângulo da câmera em graus: as paredes viradas para ela ficam baixas.
static func montar(sim: Simulation, giro: float = 45.0, lugar: String = SiteSystem.HOME) -> Dictionary:
	var p := {"pecas": {}, "pessoas": {}, "zonas": [], "moveis": [], "predios": []}
	if lugar != SiteSystem.HOME:
		_fora_do_campus(sim, p, giro, lugar)
		return p
	_escritorio(sim, p, giro)
	_terreno_do_lab(sim, p, giro)
	_nuvem(sim, p)
	_datacenters(sim, p, giro)
	_entorno(p)
	return p


# --- Escritório -------------------------------------------------------------------

static func _escritorio(sim: Simulation, p: Dictionary, giro: float) -> void:
	var tamanho := CampusSystem.office_size(sim)
	var largura := tamanho.x
	var fundo := tamanho.y
	p.escritorio = Rect2(0, 0, largura, fundo)
	p.corredor = largura - 1.5
	p.porta = Vector3(p.corredor, 0.01, fundo + 1.6)
	p.canto_fundador = Rect2(Vector2(0.2, fundo - CANTO_FUNDADOR.y - 0.2), CANTO_FUNDADOR)
	p.grade = GradeCampus.new()
	p.grade.paredes = RoomSystem.walls(sim)
	p.grade.region = Rect2i(0, 0, largura, fundo)
	p.grade.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	p.grade.update()
	_espacos(sim, p, giro)
	p.salas = RoomSystem.rooms(sim).map(func(r): return {"id": r.id, "area": RoomSystem.rect_of(r)})
	var divisorias := divisorias(p.grade.paredes, RoomSystem.rooms(sim), sim)
	for peca in divisorias:
		for onde in divisorias[peca]:
			_por_em(p, peca, onde)
	p.vagas = []
	for it in sim.state.campus.items:
		_movel(sim, p, it)
	# Vaga em pé tapada por outro móvel ou pela parede não serve.
	p.vagas = p.vagas.filter(func(v): return v.sentado or livre_em(p, v.lugar))
	_fundador(sim, p)
	_recepcao(sim, p, giro)
	_letreiro(sim, p, Vector3(largura / 2.0 - 1.4, 0, fundo + 0.75))
	# As equipes dividem o prédio: a plaquinha de cada uma fica na parede do lado.
	var livre := float(CampusSystem.build_area(sim).size.y)
	# A de Segurança só aparece depois que alguém entra nela.
	var equipes := TeamSystem.IDS.filter(func(id): return id != "safety" or not PeopleSystem.team(sim, id).is_empty())
	for i in equipes.size():
		var faixa := Rect2(0, livre * i / equipes.size(), largura, livre / equipes.size())
		p.zonas.append(_zona(ZONAS[equipes[i]][0], ZONAS[equipes[i]][1], Rect2(faixa.position, Vector2.ZERO), _ancora_lateral(faixa, giro)))


## Peças de um móvel, já no lugar. A frente aponta para z maior com rot = 0.
static func pecas_do_movel(sim: Simulation, def: Dictionary, x: int, z: int, rot: int, ocupada: bool = false) -> Array:
	var area := CampusSystem.footprint(def, x, z, rot)
	var base := Transform3D(Basis(Vector3.UP, rot * PI / 2.0), Vector3(area.position.x + area.size.x / 2.0, 0.01, area.position.y + area.size.y / 2.0))
	if bool(def.get("seat", false)):
		var luz := Pecas.variacao(3, 0, 0, Pecas.Luz.LIGADA if ocupada else Pecas.Luz.APAGADA)
		return [[def.piece, base * Transform3D(Basis(), Vector3(0, 0, MESA_Z)), luz],
			["cadeira", base * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, ASSENTO_Z)), Pecas.variacao()]]
	# Máquina que ninguém senta para usar: acesa quando há quem trabalhe com ela.
	if def.has("agents") or def.has("review"):
		return [[def.piece, base, Pecas.variacao(3, 0, 0, Pecas.Luz.LIGADA if ocupada else Pecas.Luz.APAGADA)]]
	# O catálogo mostra a logo mesmo quando o emblema em uso é outro.
	if def.piece == Logo3D.PECA:
		Logo3D.preparar(sim)
	if def.piece == "escultura":
		var emblema := Transform3D(Basis.from_scale(Vector3.ONE * ESCALA_ESCULTURA), Vector3(0, 0.4, 0))
		return [["base_escultura", base, Pecas.variacao()], [_emblema(sim), base * emblema, Pecas.variacao()]]
	return [[def.piece, base, Pecas.variacao()]]


## Tem alguém, pessoa ou agente, trabalhando neste móvel?
static func _em_uso(sim: Simulation, it: Dictionary, def: Dictionary) -> bool:
	if def.has("agents"):
		return it.team != "" and AutomationSystem.units(sim, it.team) > 0.0
	if def.has("review"):
		return not PeopleSystem.available(sim, "safety").is_empty()
	return it.person != ""


static func _movel(sim: Simulation, p: Dictionary, it: Dictionary) -> void:
	var def := CampusSystem.def_of(sim, it)
	var rot := int(it.rot)
	var area := CampusSystem.footprint(def, int(it.x), int(it.z), rot)
	var indices := []
	for peca in pecas_do_movel(sim, def, int(it.x), int(it.z), rot, _em_uso(sim, it, def)):
		_por_em(p, peca[0], peca[1], peca[2])
		indices.append([peca[0], p.pecas[peca[0]].onde.size() - 1])
	p.moveis.append({"id": it.id, "area": Rect2(area), "pecas": indices, "tapete": bool(def.get("walkable", false))})
	if bool(def.get("walkable", false)):
		return
	var centro := Rect2(area).get_center()
	var base := Transform3D(Basis(Vector3.UP, rot * PI / 2.0), Vector3(centro.x, 0.01, centro.y))
	if not bool(def.get("seat", false)):
		p.grade.fill_solid_region(area)
		for uso in _usos(def):
			var prato: Vector3 = uso[5]
			if sala_em(p, base * uso[0]) != sala_em(p, base.origin):
				continue  # do outro lado da parede
			p.vagas.append({"lugar": base * uso[0], "giro": rot * 90.0 + uso[1], "sentado": uso[2], "gesto": uso[3], "come": uso[4],
				"prato": base * prato if prato != Vector3.INF else prato})
		return
	# Do espaço da mesa, só o tampo é obstáculo: na cadeira dá para passar, mas
	# é melhor dar a volta.
	for x in range(area.position.x, area.end.x):
		for z in range(area.position.y, area.end.y):
			var local := base.affine_inverse() * Vector3(x + 0.5, 0, z + 0.5)
			if local.z < 0.0:
				p.grade.set_point_solid(Vector2i(x, z))
			else:
				p.grade.set_point_weight_scale(Vector2i(x, z), 4.0)
	var e := sim.state.find_by_id(sim.state.employees, it.person)
	if not e.is_empty():
		p.pessoas[e.id] = {"lugar": base * Vector3(0, 0, ASSENTO_Z), "giro": rot * 90.0 + 180.0, "sentado": true,
			"equipe": e.team, "candidato": false, "aviso": aviso_de(sim, e), "posto": "%s@%s" % [it.id, area.position], "tela": indices[0]}


static func _usos(def: Dictionary) -> Array:
	if USOS.has(def.piece):
		return USOS[def.piece]
	var r := []
	if def.piece == "mesa_reuniao":
		for k in CADEIRAS_REUNIAO:
			# Mesmas contas das cadeiras em pecas.py, com o y do Blender virando -z.
			var a := TAU * (k + 0.5) / CADEIRAS_REUNIAO
			var c := Vector3(cos(a) * 1.16, 0.02, -sin(a) * 1.02)
			r.append([c, rad_to_deg(atan2(-c.x, -c.z)), true, Pecas.Gesto.COMER, true, Vector3(c.x * 0.6, 0.735, c.z * 0.52)])
		return r
	for i in int(def.width):
		r.append([Vector3(i + 0.5 - int(def.width) / 2.0, 0, int(def.depth) / 2.0 + 0.4), 180.0, false, Pecas.Gesto.PARADO, false, Vector3.INF])
	return r


## Dá para ficar em pé neste ponto do escritório?
static func livre_em(p: Dictionary, ponto: Vector3) -> bool:
	var c := Vector2i(floori(ponto.x), floori(ponto.z))
	return p.grade.region.has_point(c) and not p.grade.is_point_solid(c)


## Id da sala em que o ponto está; "" no salão.
static func sala_em(p: Dictionary, ponto: Vector3) -> String:
	for s in p.salas:
		if s.area.has_point(Vector2i(floori(ponto.x), floori(ponto.z))):
			return s.id
	return ""


## Peças das paredes de dentro: peça -> [Transform3D]. Cada porta leva a placa da
## função da sala; os postes fecham só as quinas e as pontas.
static func divisorias(paredes: Dictionary, salas: Array, sim: Simulation) -> Dictionary:
	var r := {}
	var pontos := {}  # quina -> eixos das linhas que chegam nela
	for e in paredes:
		r.get_or_add("divisoria" if paredes[e] else "divisoria_porta", []).append(_na_linha(e))
		pontos.get_or_add(Vector2i(e.x, e.y), []).append(e.z)
		pontos.get_or_add(Vector2i(e.x, e.y) + (Vector2i(0, 1) if e.z == 0 else Vector2i(1, 0)), []).append(e.z)
	for c in pontos:
		if pontos[c].size() != 2 or pontos[c][0] != pontos[c][1]:
			r.get_or_add("divisoria_poste", []).append(Transform3D(Basis(), Vector3(c.x, 0.01, c.y)))
	var com_placa := {}
	for s in salas:
		var porta := Vector3i(s.door[0], s.door[1], s.door[2])
		if not com_placa.has(porta):
			com_placa[porta] = true
			r.get_or_add(RoomSystem.kind_of(sim, s).piece, []).append(_na_linha(porta))
	return r


static func _na_linha(e: Vector3i) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI / 2.0 if e.z == 0 else 0.0), Vector3(e.x + (0.0 if e.z == 0 else 0.5), 0.01, e.y + (0.5 if e.z == 0 else 0.0)))


## Camada de ruído: marca o espaço da mesa de quem ouve barulho demais. `nova` é a
## sala que o jogador está marcando, para ele ver o efeito antes de pagar.
static func camada_de_ruido(sim: Simulation, nova: Rect2i = Rect2i()) -> Dictionary:
	var r := {}
	var sala := func(ponto: Vector2) -> String: return "nova" if nova.has_point(Vector2i(ponto.floor())) else RoomSystem.room_at(sim, Vector2i(ponto.floor()))
	var fontes := RoomSystem.noise_sources(sim)
	for f in fontes:
		f.room = sala.call(f.at)
	for it in CampusSystem.desks(sim):
		var e := sim.state.find_by_id(sim.state.employees, it.person)
		if e.is_empty():
			continue
		var def := CampusSystem.def_of(sim, it)
		var onde := RoomSystem.center(def, it)
		var nivel := RoomSystem.noise_level(sim, RoomSystem.noise_at(sim, fontes, onde, sala.call(onde), e.team))
		if nivel == 0:
			continue
		var area := CampusSystem.footprint(def, int(it.x), int(it.z), int(it.rot))
		for x in range(area.position.x, area.end.x):
			for z in range(area.position.y, area.end.y):
				r.get_or_add("ruido_medio" if nivel == 1 else "ruido_alto", []).append(Transform3D(Basis(), Vector3(x + 0.5, 0.0, z + 0.5)))
	return r


## Frente do prédio: candidatos do mês e quem está sem equipe ou sem mesa.
static func _recepcao(sim: Simulation, p: Dictionary, giro: float) -> void:
	var largura: float = p.escritorio.size.x
	var z0: float = p.escritorio.end.y - CampusSystem.RECEPTION_ROWS
	var area := Rect2(0, z0, largura, CampusSystem.RECEPTION_ROWS)
	p.zonas.append(_zona("equipe", "Pessoas", p.escritorio, _ancora_lateral(area, giro)))
	var gente := sim.state.employees.filter(func(e): return not p.pessoas.has(e.id))
	gente.append_array(sim.state.candidates)
	# Entre o canto do fundador e a porta; com muita gente, a fila aperta.
	var livre := Rect2(p.canto_fundador.end.x + 0.4, z0 + 0.5, p.corredor - 1.0 - p.canto_fundador.end.x, area.size.y - 1.0)
	var passo := minf(VAGA, sqrt(livre.get_area() / maxf(gente.size(), 1.0)) * 0.8)
	var por_fila := maxi(1, floori(livre.size.x / passo) + 1)
	for i in gente.size():
		# De trás para a frente, a partir do vidro: os candidatos ficam perto da porta.
		var n: int = gente.size() - 1 - i
		_em_pe(sim, p, gente[i], Vector3(livre.position.x + (n % por_fila) * passo, 0.01, livre.end.y - n / por_fila * passo),
			sim.state.candidates.has(gente[i]))


## A peça da marca: a logo do jogador ou um dos emblemas do Blender.
static func _emblema(sim: Simulation) -> String:
	var peca: String = CampusSystem.style_of(sim, "emblem").piece
	return Logo3D.preparar(sim) if peca == Logo3D.PECA else peca


## Nome e emblema na calçada, virados para quem chega.
static func _letreiro(sim: Simulation, p: Dictionary, onde: Vector3) -> void:
	_por(p, "letreiro", onde)
	var peca := _emblema(sim)
	_por_em(p, peca, Transform3D(Basis.from_scale(Vector3.ONE * (ESCALA_LOGO if peca == Logo3D.PECA else 0.9)), onde + Vector3(0, 1.0, 0)))
	p.letreiro = {"texto": sim.state.company_name, "onde": onde + Vector3(0, 0.54, 0.135)}


## O fundador tem mesa própria na recepção, fora da área de construção: é quem
## recebe quem chega.
static func _fundador(sim: Simulation, p: Dictionary) -> void:
	if not FounderSystem.exists(sim):
		return
	var canto: Rect2 = p.canto_fundador
	var mesa := Vector3(canto.get_center().x, 0.01, canto.position.y + 1.3)
	var assento := mesa + Vector3(0, 0, MESA_Z - ASSENTO_Z)
	_por(p, "mesa", mesa, 180.0, Pecas.variacao(3, 0, 0, Pecas.Luz.LIGADA))
	var tela := ["mesa", p.pecas["mesa"].onde.size() - 1]
	_por(p, "cadeira", assento)
	p.grade.fill_solid_region(Rect2i(floori(canto.position.x), floori(mesa.z), ceili(canto.size.x), 1))
	p.pessoas[FUNDADOR] = {"lugar": assento, "giro": 0.0, "sentado": true, "equipe": "",
		"candidato": false, "aviso": "", "posto": FUNDADOR, "tela": tela}


static func _em_pe(sim: Simulation, p: Dictionary, e: Dictionary, lugar: Vector3, candidato: bool) -> void:
	p.pessoas[e.id] = {"lugar": lugar, "giro": 20.0, "sentado": false, "equipe": e.team, "candidato": candidato,
		"aviso": "" if candidato else aviso_de(sim, e), "posto": "candidato" if candidato else "livre"}


## Aviso sobre a cabeça: risco de pedir demissão, gente parada, sem mesa ou em
## conflito. Sem aviso, quem lidera mostra a insígnia.
static func aviso_de(sim: Simulation, e: Dictionary) -> String:
	if float(e.morale) < float(sim.cfg.people.morale_quit_threshold):
		return "aviso_grave"
	var relacoes := TeamSystem.bonds_of(sim, e)
	var briga: bool = not relacoes.is_empty() and relacoes[-1].value <= float(TeamSystem.cfg(sim).bond_conflict)
	if e.team == "" or briga or CampusSystem.desk_of(sim, e.id).is_empty():
		return "aviso_atencao"
	return "insignia_lider" if TeamSystem.is_leader(sim, e) else ""


# --- Espaços ----------------------------------------------------------------------

## O terreno em que o lab ainda não mora fica ao lado do escritório de hoje, com a
## frente na mesma rua. `p.lote` é onde ele acaba: os vizinhos vêm depois.
static func _terreno_do_lab(sim: Simulation, p: Dictionary, giro: float) -> void:
	p.lote = p.escritorio.end.x
	p.fundo_terreno = 0.0
	var terreno := SpaceSystem.plot(sim)
	if terreno.is_empty():
		return
	var o := SpaceSystem.plot_office(sim)
	var area := Rect2(p.lote + 2.0, p.escritorio.end.y - int(o.depth), int(o.width), int(o.depth))
	p.lote = area.end.x
	p.fundo_terreno = area.position.y
	_chao(p, "chao_obra", area, 0.002)
	var abertas := {}
	for b in terreno.blocks:
		_celulas(abertas, SpaceSystem.block_rect(o, int(b.block)))
	if not abertas.is_empty():
		_celulas(abertas, _recepcao_de(o))
		_paredes_em_volta(p, abertas, area.position, CampusSystem.style_of(sim, "floor").piece, giro, int(o.width) - 2)
	if terreno.blocks.is_empty():
		_por(p, "placa_terreno", Vector3(area.get_center().x, 0, area.end.y - 2.0), giro)
	p.zonas.append(_zona("lote", "Construir", area, Vector3(area.get_center().x, 2.6, area.position.y if not terreno.blocks.is_empty() else area.end.y - 2.0)))


static func _recepcao_de(o: Dictionary) -> Rect2i:
	return Rect2i(0, int(o.depth) - CampusSystem.RECEPTION_ROWS, int(o.width), CampusSystem.RECEPTION_ROWS)


static func _celulas(em: Dictionary, area: Rect2i) -> void:
	for x in range(area.position.x, area.end.x):
		for z in range(area.position.y, area.end.y):
			em[Vector2i(x, z)] = true


## O escritório de hoje: o que é do lab fica aceso. No prédio alugado o resto fica
## apagado, atrás de uma lona; no terreno próprio é chão batido.
static func _espacos(sim: Simulation, p: Dictionary, giro: float) -> void:
	var o := CampusSystem.office(sim)
	var piso: String = CampusSystem.style_of(sim, "floor").piece
	var porta := int(p.corredor - 0.5)
	var abertas := SpaceSystem.open_cells(sim)
	for x in int(o.width):
		for z in int(o.depth):
			if not abertas.has(Vector2i(x, z)):
				p.grade.set_point_solid(Vector2i(x, z))
	var livre := SpaceSystem.next_block(sim)
	if SpaceSystem.is_own(o):
		_chao(p, "chao_obra", p.escritorio, 0.002)
		_paredes_em_volta(p, abertas, Vector2.ZERO, piso, giro, porta)
	else:
		var tudo := {}
		_celulas(tudo, Rect2i(0, 0, int(o.width), int(o.depth)))
		_paredes_em_volta(p, tudo, Vector2.ZERO, piso, giro, porta, abertas)
		for b in SpaceSystem.total(o):
			var centro := Rect2(SpaceSystem.block_rect(o, b)).get_center()
			if SpaceSystem.block_of(sim, b).is_empty():
				_por(p, "placa_aluga", Vector3(centro.x, 0.01, centro.y), 45.0)
	if livre >= 0:
		var area := Rect2(SpaceSystem.block_rect(o, livre))
		p.zonas.push_front(_zona("espaco", "Construir", area, Vector3(area.get_center().x, 1.9, area.get_center().y)))


## Piso e paredes de uma planta feita de células, em qualquer formato. Com
## `acesas`, as células fora dela ficam no escuro e separadas por uma lona.
static func _paredes_em_volta(p: Dictionary, celulas: Dictionary, origem: Vector2, piso: String, giro: float, porta: int, acesas: Dictionary = celulas) -> void:
	var fim := 0
	for c in celulas:
		fim = maxi(fim, c.y)
	for c in celulas:
		var centro := origem + Vector2(c) + Vector2(0.5, 0.5)
		var acesa := acesas.has(c)
		_por(p, piso if acesa else "piso_apagado", Vector3(centro.x, 0.01, centro.y))
		for n in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			var onde: Vector2 = centro + Vector2(n) * 0.5
			var vira := 0.0 if n.x == 0 else 90.0
			if celulas.has(c + n):
				if acesa and not acesas.has(c + n):
					_por(p, "divisa_apagada", Vector3(onde.x, 0.01, onde.y), vira)
				continue
			if n == Vector2i(0, 1) and c.x == porta and c.y == fim:
				continue
			var i: int = c.x if n.x == 0 else c.y
			var nome := "parede_baixa"
			if _na_frente(-Vector2(n), giro):
				nome = "parede_apagada" if not acesa else ("parede_janela" if i % 3 != 0 else "parede")
			onde += Vector2(n) * 0.1
			_por(p, nome, Vector3(onde.x, 0, onde.y), vira)
		for canto in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			if celulas.has(c + Vector2i(canto.x, 0)) or celulas.has(c + Vector2i(0, canto.y)):
				continue
			var alta := _na_frente(Vector2(-canto.x, 0), giro) or _na_frente(Vector2(0, -canto.y), giro)
			var quina := centro + Vector2(canto) * 0.6
			_por(p, "coluna" if alta else "coluna_baixa", Vector3(quina.x, 0, quina.y))


# --- Compute ----------------------------------------------------------------------

## GPU alugada não mora no campus: aparece como o enlace que leva até ela.
static func _nuvem(sim: Simulation, p: Dictionary) -> void:
	if sim.state.clusters.is_empty():
		return
	var c := Vector3(p.lote + 5.5, 0, -5.0)
	_por(p, "antena", c, -30.0)
	p.zonas.append(_zona("nuvem", "Compute", Rect2(c.x - 1.5, c.z - 1.5, 3, 3), c + Vector3(0, 3.1, 0)))


static func _datacenters(sim: Simulation, p: Dictionary, giro: float) -> void:
	var x := _predios(sim, p, giro, SiteSystem.HOME, p.lote + 3.0)
	# Lab sem nenhum prédio, aqui ou fora: a placa convida a construir.
	if sim.state.datacenters.is_empty():
		x = _placa_de_terreno(p, Vector2(x, 0))
	p.limites = Rect2(-0.5, p.fundo_terreno - 1.5, x + 1.0, maxf(p.escritorio.end.y, 8.0) + 2.5 - p.fundo_terreno)


static func _placa_de_terreno(p: Dictionary, onde: Vector2) -> float:
	var livre := Rect2(onde, Vector2(8, 7))
	_chao(p, "chao_obra", livre, 0.005)
	_por(p, "placa_terreno", Vector3(onde.x + 4, 0, onde.y + 3.5), 45.0)
	p.zonas.append(_zona("terreno", "Compute", livre, Vector3(onde.x + 4, 2.2, onde.y + 3.5)))
	return livre.end.x


## Os prédios do lab num lugar, lado a lado a partir de `x`. Devolve onde o último
## acaba; `p.fundo_terreno` fica com o ponto mais ao fundo.
static func _predios(sim: Simulation, p: Dictionary, giro: float, lugar: String, x: float) -> float:
	var fundo: float = p.fundo_terreno
	for dc in SiteSystem.buildings(sim, lugar):
		var tier := RackSystem.tier_of(sim, dc)
		# A frente acompanha a do escritório: prédio fundo cresce para trás, sem cobrir a rua.
		var area := Rect2(x, minf(0.0, p.escritorio.end.y - int(tier.depth)), int(tier.width), int(tier.depth))
		fundo = minf(fundo, area.position.y)
		var centro := Vector3(area.get_center().x, 0, area.get_center().y)
		_sala(p, area, "piso_datacenter", giro, -1, false)
		p.predios.append({"id": dc.id, "area": area})
		for it in dc.items:
			_peca_datacenter(sim, p, area.position, dc, it)
		if FaultSystem.in_blackout(dc):
			_por_em(p, "aviso_energia", Transform3D(Basis.from_scale(Vector3.ONE * 1.8), centro + Vector3(0, 3.4, 0)))
		p.zonas.append(_zona("dc_" + str(dc.id), "Compute", area, Vector3(centro.x, 2.6, area.position.y)))
		x = area.end.x + 2.0
	p.fundo_terreno = fundo
	return x


# --- Fora do campus ---------------------------------------------------------------

## Um terreno do lab em outro lugar. O `escritorio` vazio, na beira da rua, só
## alinha a frente dos prédios.
static func _fora_do_campus(sim: Simulation, p: Dictionary, giro: float, lugar: String) -> void:
	p.escritorio = Rect2(0, 8, 0, 0)
	p.corredor = 0.0
	p.porta = Vector3(0, 0.01, 9.6)
	p.lote = 0.0
	p.fundo_terreno = 0.0
	p.grade = GradeCampus.new()
	p.salas = []
	p.vagas = []
	var x := _predios(sim, p, giro, lugar, 5.0)
	if SiteSystem.buildings(sim, lugar).is_empty():
		x = _placa_de_terreno(p, Vector2(x, 1.0))
	p.limites = Rect2(-1.0, p.fundo_terreno - 1.5, x + 1.5, 10.5 - p.fundo_terreno)
	_letreiro(sim, p, Vector3(2.0, 0, 7.0))
	_paisagem(p, giro, CENAS[SiteSystem.def_of(sim, lugar).scene])


static func _paisagem(p: Dictionary, giro: float, cena: Dictionary) -> void:
	var tudo: Rect2 = p.limites
	_chao(p, cena.chao, tudo.grow(150.0), -0.04)
	var rua := Rect2(tudo.position.x - 150.0, 9.6, tudo.size.x + 300.0, RUA)
	_chao(p, cena.rua, rua, -0.02)
	var livres := [rua.grow(0.9), tudo.grow(1.6)]
	# A linha de alta tensão chega ao lado da rua, sempre pelo mesmo lugar.
	for i in range(-3, 4):
		var torre := Vector2(tudo.get_center().x + i * 16.0 + 8.0, rua.end.y + 5.0)
		_por(p, "torre_energia", Vector3(torre.x, 0, torre.y), 90.0)
		livres.append(Rect2(torre, Vector2.ZERO).grow(2.0))
	if cena.has("mar"):
		var mar := Rect2(rua.position.x, tudo.position.y - float(cena.mar) - 160.0, rua.size.x, 160.0)
		_chao(p, "chao_mar", mar, -0.03)
		livres.append(mar.grow(1.5))
	for f in cena.fundo:
		_ao_fundo(p, giro, f, livres)
	_espalhar(p, tudo, livres, cena.plantas, cena.falha)


## Fileiras só do lado de lá da câmera: na frente, peça alta taparia os prédios.
static func _ao_fundo(p: Dictionary, giro: float, fundo: Dictionary, livres: Array) -> void:
	var tudo: Rect2 = p.limites
	var passo: float = fundo.passo
	for lado in [Vector2(0, -1), Vector2(-1, 0), Vector2(1, 0)]:
		if not _na_frente(-lado, giro):
			continue
		for f in int(fundo.vezes):
			var longe: float = fundo.longe + f * passo
			for i in range(-2, ceili((tudo.size.x if lado.x == 0 else tudo.size.y) / passo) + 2):
				var ao_longo := (i + 0.5 * (f % 2)) * passo
				var onde := Vector2(tudo.position.x + ao_longo, tudo.position.y - longe) if lado.x == 0 \
					else Vector2((tudo.position.x if lado.x < 0 else tudo.end.x) + lado.x * longe, tudo.position.y + ao_longo)
				var area := Rect2(onde, Vector2.ZERO).grow(passo * 0.4)
				if livres.any(func(r): return r.intersects(area)):
					continue
				livres.append(area)
				var peca: String = fundo.pecas[posmod(i + f, fundo.pecas.size())]
				_por(p, peca, Vector3(onde.x, 0, onde.y), float(hash(Vector2i(i, f)) % 360) if peca in ["montanha", "rocha"] else 0.0)


static func _peca_datacenter(sim: Simulation, p: Dictionary, origem: Vector2, dc: Dictionary, it: Dictionary) -> void:
	var def := RackSystem.def_of(sim, it.item_id)
	var luz := Pecas.Luz.LIGADA
	if it.lot != "" and not RackSystem.has_arrived(sim, RackSystem.lot_of(sim, it)):
		def = def.merged({"piece": "dc_caixote"}, true)  # cópia: a definição é do catálogo
	elif FaultSystem.is_down(it):
		luz = Pecas.Luz.APAGADA
		var meio := Rect2(CampusSystem.footprint(def, int(it.x), int(it.z), int(it.rot))).get_center() + origem
		_por(p, "aviso_conserto", Vector3(meio.x, 2.65, meio.y), 45.0)
		if def.has("leak_reach"):
			_por(p, "poca", Vector3(meio.x, 0.0, meio.y))
	elif def.has("backup_share"):
		luz = Pecas.Luz.LIGADA if FaultSystem.in_blackout(dc) else Pecas.Luz.APAGADA
	elif it.lot != "":
		if not it.on:
			luz = Pecas.Luz.APAGADA
		elif float(it.cool) < 0.995 or IncidentSystem.is_offline(sim):
			luz = Pecas.Luz.FALHA
	var indices := []
	for peca in pecas_do_movel(sim, def, int(it.x), int(it.z), int(it.rot)):
		_por_em(p, peca[0], peca[1].translated(Vector3(origem.x, 0, origem.y)), Pecas.variacao(3, 0, 0, luz))
		indices.append([peca[0], p.pecas[peca[0]].onde.size() - 1])
	var area := Rect2(CampusSystem.footprint(def, int(it.x), int(it.z), int(it.rot)))
	area.position += origem
	p.moveis.append({"id": it.id, "area": area, "pecas": indices, "tapete": false})


## Camada de calor: uma tampa por rack, com cor e barras, e uma argola em quem
## está ligado a um switch. `items` pode ser uma montagem que ainda não existe.
static func camada_de_calor(sim: Simulation, origem: Vector2, items: Array, clima: float = 1.0) -> Dictionary:
	var r := {}
	var cool := RackSystem.cooling(sim, items, FaultSystem.is_down, clima)
	var rede := RackSystem.network(sim, items, FaultSystem.is_down)
	for i in cool:
		var it: Dictionary = items[i]
		var onde := Transform3D(Basis(Vector3.UP, int(it.rot) * PI / 2.0), Vector3(origem.x + int(it.x) + 0.5, 0.01, origem.y + int(it.z) + 0.5))
		var nome := "calor_frio" if cool[i] >= 0.995 else ("calor_morno" if cool[i] >= 0.5 else "calor_quente")
		r.get_or_add(nome, []).append(onde)
		if rede.has(i):
			r.get_or_add("rede_ligada", []).append(onde)
	return r


# --- Entorno ----------------------------------------------------------------------

static func _entorno(p: Dictionary) -> void:
	var tudo: Rect2 = p.limites
	_chao(p, "chao_gramado", tudo.grow(150.0), -0.04)
	var rua := Rect2(tudo.position.x - 150.0, p.escritorio.end.y + 1.6, tudo.size.x + 300.0, RUA)
	var travessa := Rect2(p.lote + 0.6, tudo.position.y - 150.0, 1.8, tudo.size.y + 300.0)
	var entrada := Rect2(p.corredor - 0.7, p.escritorio.end.y, 1.4, 1.7)
	_chao(p, "chao_caminho", rua, -0.02)
	_chao(p, "chao_caminho", travessa, -0.015)
	_chao(p, "chao_caminho", entrada, -0.01)
	var livres := [rua.grow(0.9), travessa.grow(0.9), p.escritorio.grow(1.6)]
	for z in p.zonas:
		livres.append(z.area.grow(1.6))
	_espalhar(p, tudo, livres, ["arvore"], 45)


## Plantas em volta. Grade com desvio fixo por posição: a árvore não pula quando o
## prédio cresce. `falha` é quantas vagas em cada 100 ficam vazias.
static func _espalhar(p: Dictionary, tudo: Rect2, livres: Array, plantas: Array, falha: int) -> void:
	var passo := 4.5
	var fora := tudo.grow(22.0)
	for i in range(floori(fora.position.x / passo), ceili(fora.end.x / passo)):
		for j in range(floori(fora.position.y / passo), ceili(fora.end.y / passo)):
			var h := hash(Vector2i(i, j))
			if h % 100 < falha:
				continue
			var ponto := Vector2(i * passo + (h / 100 % 100) / 40.0, j * passo + (h / 10000 % 100) / 40.0)
			if livres.all(func(r): return not r.has_point(ponto)):
				_por(p, plantas[h / 1000 % plantas.size()], Vector3(ponto.x, 0, ponto.y), h % 360)


# --- Peças ------------------------------------------------------------------------

static func _zona(id: String, painel: String, area: Rect2, ancora: Vector3) -> Dictionary:
	return {"id": id, "painel": painel, "area": area, "ancora": ancora}


static func _por(p: Dictionary, nome: String, pos: Vector3, giro: float = 0.0, dados: Color = Pecas.variacao()) -> void:
	_por_em(p, nome, Transform3D(Basis(Vector3.UP, deg_to_rad(giro)), pos), dados)


static func _por_em(p: Dictionary, nome: String, onde: Transform3D, dados: Color = Pecas.variacao()) -> void:
	if not p.pecas.has(nome):
		p.pecas[nome] = {"onde": [], "dados": []}
	p.pecas[nome].onde.append(onde)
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
