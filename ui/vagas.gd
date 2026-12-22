class_name Vagas
extends RefCounted
## Escolha de quem o lab procura. É a primeira decisão da partida e depois mora
## na aba Pessoas.

const AREAS := [
	["", "Qualquer área", "Lista variada, para comparar perfis."],
	["research", "Pesquisa", "Rende na equipe de Pesquisa, que destrava técnicas."],
	["engineering", "Engenharia", "Rende em Treino e Produto."],
	["data", "Dados", "Ajuda um pouco em todas as equipes."],
	["safety", "Segurança", "Confere o trabalho dos modelos na equipe de Segurança e deixa os do Treino mais seguros."],
]


## Botões das áreas, um por linha. `ao_abrir` roda depois que as vagas abrem.
static func escolher(sim: Simulation, ao_abrir: Callable = Callable()) -> VBoxContainer:
	var caixa := UIKit.vbox(8)
	for a in AREAS:
		var linha := UIKit.hbox(12)
		var b := UIKit.button(a[1], func():
			if UIKit.act(sim.open_jobs(a[0])) and ao_abrir.is_valid():
				ao_abrir.call())
		b.custom_minimum_size = Vector2(180, 38)
		linha.add_child(b)
		var texto := UIKit.wrap(a[2], 14)
		texto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		linha.add_child(texto)
		caixa.add_child(linha)
	return caixa


static func explicacao(sim: Simulation) -> String:
	return "Pedir uma área traz mais gente dela e deixa menos opções nas outras. Chegam %d candidatos por mês e nada disso custa dinheiro: você só paga quem contratar." % int(sim.cfg.people.candidate_pool_size)


## Troca de área com as vagas já abertas.
static func trocar(sim: Simulation) -> HBoxContainer:
	var linha := UIKit.hbox(8)
	linha.add_child(UIKit.label("Procurar", 14))
	var atual := AREAS.find_custom(func(a): return a[0] == str(sim.state.jobs.area))
	linha.add_child(UIKit.option(AREAS.map(func(a): return [a[1], a[0]]), atual, func(id): UIKit.act(sim.open_jobs(id))))
	linha.add_child(UIKit.muted("A troca vale para a lista do mês que vem.", 13))
	return linha
