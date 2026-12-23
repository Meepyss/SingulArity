class_name Multidao
extends RefCounted
## Quem anda no campus não passa por dentro dos outros: olha um pouco à frente,
## escolhe o lado com mais espaço e, sem espaço, espera a vez. Só decide o próximo
## passo; o caminho até lá é do Caminhos.
##
## Quem está sentado não conta: a cadeira já é obstáculo no Caminhos.

const ESPACO := 0.36      # entre o meio de duas pessoas; menos que isso é atravessar
const FOLGA := 0.58       # quanto cada um prefere deixar, se houver espaço
const VISTA := 1.2        # até onde alguém repara nos outros
const ADIANTE := 0.7      # segundos de caminhada previstos ao escolher o lado
const PACIENCIA := 4.0    # metros que já teria andado, até pedir licença e passar rente
const FILA := 15.0        # o mesmo para quem está numa fila que anda
const CEDE := 2.0         # metros em que quem pediu licença ignora os outros
const DESCANSO := 3       # quem está parado só reconsidera a cada tantos quadros
## Ângulos tentados, em graus. No empate vence o primeiro: todos desviam para a
## direita, então dois que se encontram de frente nunca escolhem o mesmo lado.
const ANGULOS := [0.0, 20.0, -20.0, 40.0, -40.0, 65.0, -65.0, 95.0, -95.0, 140.0, -140.0]
const LADO_MEDO := 3.0    # quanto pesa passar perto de alguém contra sair do rumo
const VIRAR_DE_NOVO := 0.35  # quanto pesa mudar de ideia a cada quadro

var _baldes := {}  # quadrado de VISTA metros -> [pessoas em pé]


static func _balde(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / VISTA), floori(p.z / VISTA))


## Anota onde cada pessoa em pé está neste quadro.
func situar(gente: Dictionary) -> void:
	_baldes.clear()
	for g in gente.values():
		if not g.longe and not (g.rota.is_empty() and g.alvo.get("sentado", false)):
			_baldes.get_or_add(_balde(g.pos), []).append(g)


func perto(g: Dictionary) -> Array:
	var r := []
	var b := _balde(g.pos)
	for x in range(b.x - 1, b.x + 2):
		for z in range(b.y - 1, b.y + 2):
			for o in _baldes.get(Vector2i(x, z), []):
				if o != g and not o.longe and o.pos.distance_squared_to(g.pos) < VISTA * VISTA:
					r.append(o)
	return r


## Quem começa a andar neste quadro já conta para os seguintes.
func entrar(g: Dictionary) -> void:
	_baldes.get_or_add(_balde(g.pos), []).append(g)


## Para onde ir neste quadro, a até `falta` metros. O mesmo ponto quer dizer esperar.
## `passou` são os segundos do quadro e `velocidade`, os metros por segundo.
func passo(g: Dictionary, falta: float, passou: float, velocidade: float, caminhos: Caminhos) -> Vector3:
	var ate: Vector3 = g.rota[0]
	var rumo: Vector3 = ate - g.pos
	rumo.y = 0.0
	var reto: Vector3 = ate if rumo.length() <= falta else g.pos + rumo.normalized() * falta
	g.cede = maxf(0.0, g.cede - falta)
	if g.parado > 0.5 and g.vai.is_zero_approx() and g.cede <= 0.0:
		g.vez = (g.get("vez", 0) + 1) % DESCANSO
		if g.vez != 0:
			g.parado += falta
			return g.pos
	var outros := perto(g)
	if outros.is_empty() or rumo.is_zero_approx() or g.cede > 0.0:
		g.parado = 0.0
		if g.fora and caminhos.tapado(reto) and not caminhos.tapado(ate):
			g.refazer = true  # desviou para trás de um móvel: espera o caminho novo
			return _guardar(g, g.pos, passou)
		return _guardar(g, reto, passou)
	var frente := rumo.normalized()
	var alcance := minf(falta, rumo.length())
	var antes: Vector3 = g.vai
	var melhor: Vector3 = g.pos
	# Esperar é melhor do que andar para trás, menos para quem já está em cima de alguém.
	var nota := 2.2 if outros.all(func(o): return o.pos.distance_to(g.pos) >= ESPACO * 0.9) else 6.0
	for i in ANGULOS.size():
		if absf(ANGULOS[i]) / 45.0 >= nota:
			break  # daqui em diante só piora
		var dir := frente.rotated(Vector3.UP, deg_to_rad(ANGULOS[i]))
		var onde: Vector3 = reto if i == 0 else g.pos + dir * alcance
		# Sair da rota só para onde dá para pisar; a rota em si já foi conferida.
		if (i > 0 or g.fora) and caminhos.tapado(onde):
			continue
		var n := absf(ANGULOS[i]) / 45.0
		if not antes.is_zero_approx():
			n += VIRAR_DE_NOVO * (1.0 - antes.normalized().dot(dir))
		for o in outros:
			var d: Vector3 = onde - o.pos
			d.y = 0.0
			var agora := d.length()
			if agora < ESPACO and agora <= Vector2(g.pos.x - o.pos.x, g.pos.z - o.pos.z).length() + 0.0001:
				n = INF
				break
			# Menor distância entre os dois se ambos seguirem assim.
			var v: Vector3 = dir * velocidade - o.vai
			var t := clampf(-d.dot(v) / maxf(v.length_squared(), 0.0001), 0.0, ADIANTE)
			var folga := (d + v * t).length()
			if folga < FOLGA:
				n += LADO_MEDO * (1.0 - folga / FOLGA) * (1.0 - 0.6 * t / ADIANTE)
		if n < nota:
			nota = n
			melhor = onde
	if melhor != reto:
		g.fora = true
	# Dar voltas no mesmo lugar também é não avançar.
	if ate.distance_to(melhor) > ate.distance_to(g.pos) - 0.3 * falta:
		g.parado += falta
		if g.parado > (FILA if _na_fila(g, ate, frente, outros) else PACIENCIA):
			g.cede = CEDE
			g.parado = 0.0
	else:
		g.parado = maxf(0.0, g.parado - falta)
	return _guardar(g, melhor, passou)


## Alguém logo à frente vai para o mesmo lado: é esperar a vez, não pedir licença.
func _na_fila(g: Dictionary, ate: Vector3, frente: Vector3, outros: Array) -> bool:
	return outros.any(func(o): return not o.rota.is_empty() and o.pos.distance_to(g.pos) < ESPACO * 2.0 \
		and o.pos.distance_to(ate) < g.pos.distance_to(ate) and (o.rota[0] - o.pos).dot(frente) > 0.0)


func _guardar(g: Dictionary, onde: Vector3, passou: float) -> Vector3:
	g.vai = (onde - g.pos) / maxf(passou, 0.0001)
	g.vai.y = 0.0
	return onde
