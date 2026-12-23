class_name Rotina
extends RefCounted
## O dia de cada pessoa no campus: a que horas chega, almoça, faz pausa e vai
## para casa. Só apresentação: a produção segue o calendário e não olha para cá.
##
## Tudo sai do id da pessoa e do dia, sem sorteio guardado: carregar a partida
## devolve todo mundo ao que estava fazendo. A jornada vem do ritmo de trabalho
## (`people.work_paces`), então Crunch deixa a luz acesa até mais tarde.

const CASA := "casa"
const TRABALHO := "trabalho"
const REFEICAO := "refeicao"
const PAUSA := "pausa"

const FRASES := {TRABALHO: "trabalhando", REFEICAO: "almoçando", PAUSA: "em pausa", CASA: "indo para casa"}

const ALMOCO := 11.8
const ALMOCO_DURA := 1.2
const TURNOS_ALMOCO := 3       # a equipe almoça em turnos, para a copa dar conta
const CAFES := [[10.2, 0.6], [14.4, 1.5]]  # [a partir de, espalhados por tantas horas]
const CAFE_DURA := 0.9         # com a ida e a volta
const JANTAR := 18.4           # só em jornada que passa das 20h
const JANTAR_DURA := 1.0
const ESPALHA := 0.6           # ninguém sai no mesmo minuto
const ADIANTA := 1.0           # chega até esta parte de hora antes da entrada...
const ATRASA := 0.2            # ...ou até esta depois


## Horário de entrada e saída do ritmo de trabalho atual.
static func jornada(sim: Simulation) -> Vector2:
	var ritmo: Dictionary = sim.cfg.people.work_paces[sim.state.work_pace]
	return Vector2(float(ritmo.start_hour), float(ritmo.end_hour))


## Agenda de um dia: [[hora de início, o quê]], em ordem. Antes da primeira
## linha a pessoa está em casa. `abertura`: dia em que as vagas abriram, em que os
## candidatos vêm na hora para o jogador poder contratar com o relógio parado.
static func agenda(id: String, dia: int, horas: Vector2, candidato: bool = false, abertura: bool = false) -> Array:
	if candidato:
		return [[0.0 if abertura else horas.x + _parte(id, 0), TRABALHO], [horas.y - 1.0 + _parte(id, 1) * ESPALHA, CASA]]
	# O fundador abre e fecha o escritório.
	var fundador := id == PlantaCampus.FUNDADOR
	var r := [[0.0 if fundador else chegada(id, dia, horas), TRABALHO]]
	var cafe: float = CAFES[0][0] + _parte(id, dia * 2 + 10) * CAFES[0][1]
	_intervalo(r, cafe, CAFE_DURA, PAUSA)
	_intervalo(r, ALMOCO + hash(id) % TURNOS_ALMOCO * ALMOCO_DURA / 2.0, ALMOCO_DURA, REFEICAO)
	_intervalo(r, CAFES[1][0] + _parte(id, dia * 2 + 11) * CAFES[1][1], CAFE_DURA, PAUSA)
	if horas.y > 20.0:
		_intervalo(r, JANTAR + _parte(id, 2) * ESPALHA, JANTAR_DURA, REFEICAO)
	r.append([horas.y + (ESPALHA + 0.2 if fundador else _parte(id, 3) * ESPALHA), CASA])
	return r


## A que horas a pessoa quer estar no posto. Metade é costume dela (uns chegam
## sempre cedo), metade é o dia: a ordem de chegada muda a cada manhã.
static func chegada(id: String, dia: int, horas: Vector2) -> float:
	return horas.x + lerpf(-ADIANTA, ATRASA, (_parte(id, 0) + _parte(id, -1 - dia)) / 2.0)


static func _intervalo(r: Array, inicio: float, dura: float, o_que: String) -> void:
	r.append([inicio, o_que])
	r.append([inicio + dura, TRABALHO])


## O que a agenda manda fazer nesta hora: {fazer, ate}. `ate` é a hora em que muda.
static func agora(a: Array, hora: float) -> Dictionary:
	var fazer := CASA
	for linha in a:
		if hora < linha[0]:
			return {"fazer": fazer, "ate": linha[0]}
		fazer = linha[1]
	return {"fazer": fazer, "ate": INF}


## Número fixo de 0 a 1 para a pessoa e o assunto.
static func _parte(id: String, assunto: int) -> float:
	return hash([id, assunto]) % 1000 / 1000.0
