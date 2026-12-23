class_name Pensamentos
extends Node3D
## Balões de pensamento sobre a equipe. Cada um mostra algo que está mesmo mexendo
## com a pessoa (ver MoodSystem): contorno verde e seta para cima se ajuda, vermelho
## e seta para baixo se atrapalha, com o símbolo do motivo.
##
## Só alguns pensam ao mesmo tempo: o balão é um evento, não um rótulo fixo. Quem
## sofre mais pensa com mais frequência. A vez de cada um sai do id e do relógio dos
## gestos, então nada entra no save nem gasta sorteio da partida.

const DURA := 6.0              # segundos de um balão
const VEZ := 24.0              # de quanto em quanto tempo cada pessoa pode pensar
const INTERVALO := 0.25         # segundos entre duas conferências de quem está na vez
const PESO_CHEIO := 12.0       # motivo deste tamanho para cima aparece em toda vez
const CHANCE_MIN := 0.3
const MAX := 7                 # balões ao mesmo tempo
const ESPACO := 1.6            # metros entre dois balões, na vista normal
const PERTO := 13.0            # altura da vista, em metros, em que o texto cabe
const TROCA := 7.0             # quem está selecionado muda de assunto a cada tanto
const ALTURA := 1.72
const ALTURA_COM_AVISO := 2.3  # por cima do losango, da bola ou da insígnia
const ESTALO := 0.25           # segundos para o balão abrir

var com_texto := {}            # quem já tem o pensamento escrito na interface

var _tempo := 0.0
var _ate_sortear := 0.0
var _ativos := {}              # pessoa -> {pensamento, resta}
var _vez := {}                 # pessoa -> última vez que já foi decidida
var _do_foco := {}             # {pessoa, troca, pensamento} de quem está selecionado
var _malhas := {}              # peça -> MultiMesh


func limpar() -> void:
	_ativos.clear()
	_vez.clear()
	_do_foco = {}


## O estado da partida mudou: some o balão cujo motivo acabou.
func conferir() -> void:
	_do_foco = {}
	var sim := GameState.sim
	for id in _ativos.keys():
		var e := sim.state.find_by_id(sim.state.employees, id)
		var p: Dictionary = _ativos[id].pensamento
		if e.is_empty() or not MoodSystem.strong(sim, e).any(func(x): return x.id == p.id and (x.value > 0.0) == p.good):
			_ativos.erase(id)


func passar(campus: Campus, passou: float) -> void:
	_tempo += passou
	for id in _ativos.keys():
		_ativos[id].resta -= passou
		if _ativos[id].resta <= 0.0 or campus.onde_esta(id) == Vector3.INF:
			_ativos.erase(id)
	_ate_sortear -= passou
	if passou > 0.0 and _ate_sortear <= 0.0:
		_ate_sortear = INTERVALO
		_sortear(campus)
	_desenhar(campus)


func _sortear(campus: Campus) -> void:
	var sim := GameState.sim
	var espaco := ESPACO * campus.camera.camera.size / 17.0
	for g in campus.presentes():
		var h := hash([g.id, "pensa"])
		var vez := floori((_tempo + h % 1000 / 1000.0 * VEZ) / VEZ)
		if _vez.get_or_add(g.id, vez) == vez:  # quem acabou de aparecer espera a próxima vez
			continue
		if _ativos.size() >= MAX:
			return  # a vez de quem falta não se perde: tenta de novo quando abrir lugar
		if _ativos.keys().any(func(id): return campus.onde_esta(id).distance_to(g.pos) < espaco):
			continue
		_vez[g.id] = vez
		var sorte := hash([g.id, vez])
		var p := MoodSystem.thought(sim, sim.state.find_by_id(sim.state.employees, g.id), sorte)
		if not p.is_empty() and sorte / 7 % 1000 / 1000.0 < clampf(absf(p.value) / PESO_CHEIO, CHANCE_MIN, 1.0):
			_ativos[g.id] = {"pensamento": p, "resta": DURA}


## O que dá para ler agora: [{pessoa, pensamento}]. Quem está em foco vem primeiro e
## sempre tem o que dizer, se algo pesa.
func falas(campus: Campus, foco: String) -> Array:
	var r := []
	var p := _pensamento_do_foco(foco) if campus.onde_esta(foco) != Vector3.INF else {}
	if not p.is_empty():
		r.append({"pessoa": foco, "pensamento": p})
	if campus.camera.camera.size <= PERTO:
		for id in _ativos:
			if id != foco:
				r.append({"pessoa": id, "pensamento": _ativos[id].pensamento})
	return r


func _pensamento_do_foco(id: String) -> Dictionary:
	if _ativos.has(id):
		return _ativos[id].pensamento
	var troca := int(_tempo / TROCA)
	if _do_foco.get("pessoa", "") != id or _do_foco.troca != troca:
		var e := GameState.sim.state.find_by_id(GameState.sim.state.employees, id)
		_do_foco = {"pessoa": id, "troca": troca, "pensamento": MoodSystem.thought(GameState.sim, e, hash([id, troca])) if not e.is_empty() else {}}
	return _do_foco.pensamento


# --- Desenho ----------------------------------------------------------------------

## Tamanho constante na tela e de frente para a câmera, como os avisos.
func _desenhar(campus: Campus) -> void:
	var onde := {}  # peça -> [Transform3D]
	var escala := campus.camera.camera.size / 17.0
	var frente := campus.camera.camera.global_basis.orthonormalized()
	for id in _ativos:
		if com_texto.has(id):
			continue
		var a: Dictionary = _ativos[id]
		var alto := ALTURA_COM_AVISO + 0.45 * (escala - 1.0) if campus.planta.pessoas[id].aviso != "" else ALTURA
		var estalo := _estalo(DURA - a.resta) * minf(1.0, a.resta / ESTALO)
		var t := Transform3D(frente.scaled(Vector3.ONE * maxf(0.01, escala * estalo)), campus.onde_esta(id) + Vector3(0, alto, 0))
		for peca in ["balao_bom" if a.pensamento.good else "balao_ruim", a.pensamento.piece]:
			onde.get_or_add(peca, []).append(t)
	for peca in onde:
		if not _malhas.has(peca):
			var no := Pecas.varias(peca, range(MAX).map(func(_i): return Transform3D()))
			no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(no)
			_malhas[peca] = no.multimesh
	for peca in _malhas:
		var lista: Array = onde.get(peca, [])
		_malhas[peca].visible_instance_count = lista.size()
		for i in lista.size():
			_malhas[peca].set_instance_transform(i, lista[i])


## Abre passando um pouco do tamanho e volta.
func _estalo(t: float) -> float:
	var x := clampf(t / ESTALO, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * x * x * x + 1.7 * x * x
