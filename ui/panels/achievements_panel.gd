extends GamePanel
## Conquistas: as desta partida, as da coleção do jogador e quanto falta para
## cada uma.

const COLUNAS := 3
const PERTO := 3
const FILTROS := [["Todas", ""], ["Faltam nesta partida", "faltam"], ["Ganhas nesta partida", "ganhas"], ["Nunca ganhas", "nunca"]]

var _filtro := ""


func rebuild() -> void:
	UIKit.clear(content)
	if sim == null:
		return
	var todas := sim.data.get_all("achievement")
	var aqui := sim.state.achievements
	var colecao := Colecao.ler()
	var metricas := sim.state.metrics()
	var na_colecao := todas.filter(func(d): return colecao.has(d.id)).size()

	var resumo := UIKit.hbox(12)
	for k in [["Nesta partida", aqui.size()], ["Na sua coleção", na_colecao]]:
		var kpi := UIKit.kpi(k[0], "%d de %d" % [k[1], todas.size()])
		resumo.add_child(_com_grafico(kpi, BarraMetas.new(k[1], todas.size())))
	content.add_child(resumo)

	var perto := AchievementSystem.nearest(sim, PERTO)
	if not perto.is_empty() and not sim.state.is_game_over():
		content.add_child(UIKit.heading("Quase lá", 16))
		var linha := UIKit.hbox(10)
		for def in perto:
			linha.add_child(_cartao(def, aqui, colecao, metricas))
		content.add_child(linha)

	var filtro := UIKit.option(FILTROS, FILTROS.find_custom(func(f): return f[1] == _filtro), func(f):
		_filtro = f
		rebuild())
	filtro.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	content.add_child(filtro)

	var vazia := true
	for cat in DataRegistry.ACHIEVEMENT_CATEGORIES:
		var da_categoria := Conquistas.da_categoria(sim.data, cat)
		var vistas := da_categoria.filter(func(d): return _passa(d.id, aqui, colecao))
		if vistas.is_empty():
			continue
		vazia = false
		content.add_child(Conquistas.categoria(cat, da_categoria.filter(func(d): return aqui.has(d.id)).size(), da_categoria.size(),
			vistas.map(func(d): return _cartao(d, aqui, colecao, metricas)), COLUNAS))
	if vazia:
		content.add_child(UIKit.muted("Nenhuma conquista neste filtro."))


func _passa(id: String, aqui: Dictionary, colecao: Dictionary) -> bool:
	match _filtro:
		"faltam":
			return not aqui.has(id)
		"ganhas":
			return aqui.has(id)
		"nunca":
			return not colecao.has(id)
	return true


func _cartao(def: Dictionary, aqui: Dictionary, colecao: Dictionary, metricas: Dictionary) -> Control:
	var secreta: bool = def.get("secret", false)
	return Conquistas.cartao(sim, def, str(aqui.get(def.id, "")), colecao.get(def.id, {}),
		{} if secreta else AchievementSystem.progress(sim, def, metricas))
