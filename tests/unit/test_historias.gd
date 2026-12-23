extends TestCase
## Histórias inesperadas: elenco, escolha, volta meses depois, chance que muda com o
## estado, lembranças na moral e save.

var data: DataRegistry
var sim: Simulation


func before_each() -> void:
	data = DataRegistry.new()
	data.load_dir("res://data")
	sim = Simulation.create_new(data, 9)
	sim.state.cash = 50000000
	# O sorteio do jogo não pode entrar no meio de um teste.
	sim.state.stories.next = "2099-01-01"


func _pessoa(nome: String = "Ana Silva") -> Dictionary:
	var p := PeopleSystem.generate_candidate(sim)
	p.merge({"name": nome, "hired": sim.clock.date.to_iso(), "team": "research"}, true)
	sim.state.employees.append(p)
	return p


func _elenco(papeis: Dictionary) -> Dictionary:
	var out := {}
	for papel in papeis:
		out[papel] = {"kind": "person", "id": papeis[papel].id, "name": papeis[papel].name}
	return out


func _abrir(id: String, papeis: Dictionary = {}) -> Dictionary:
	StorySystem.start(sim, id, _elenco(papeis))
	return sim.state.stories.pending.back()


## Corre até a volta e força o lado, sem depender da sorte.
func _voltar(chance: float) -> void:
	sim.cfg.stories.chance_min = chance
	sim.cfg.stories.chance_max = chance
	sim.state.stories.later[0].date = sim.clock.date.to_iso()
	StorySystem.tick_day(sim)


func test_dados_validos() -> void:
	data.validate_references()
	assert_eq(data.errors, [] as Array[String], "\n".join(data.errors))
	assert_true(data.get_all("story").filter(func(s): return not s.get("chain", false)).size() >= 36)


func test_toda_historia_da_escolha_de_verdade() -> void:
	for s in data.get_all("story"):
		assert_true(s.choices.size() >= 2 and s.choices.size() <= 3, s.id)
		assert_true(s.choices.any(func(c): return c.has("later")), "%s não volta" % s.id)
		assert_true(s.text.length() <= 130, "%s: texto longo para a tela" % s.id)
		for c in s.choices:
			assert_true(c.name.length() <= 38, "%s: \"%s\" não cabe" % [s.id, c.name])
			assert_true(c.has("later") or not c.effects.is_empty() or c.has("cost_months"), "%s/%s não muda nada" % [s.id, c.id])
			# Quem não decide a tempo não pode perder dinheiro sem ter escolhido.
			if c.id == s.default_choice:
				assert_true(float(c.get("cost_months", 0.0)) <= 0.12, "%s: a padrão custa caro" % s.id)


func test_erro_de_digitacao_nos_dados_e_pego() -> void:
	var ruim := DataRegistry.new()
	ruim.load_text(JSON.stringify({"type": "story", "items": [{"id": "x", "name": "X", "text": "{z} chegou", "cast": {"a": "qualquer"},
		"default_choice": "nada", "choices": [{"id": "s", "name": "Sim", "effects": {"moral": 3, "people": {"b": {"morale": 1}}}}]}]}))
	assert_eq(ruim.errors.size(), 5, "\n".join(ruim.errors))


func test_elenco_respeita_o_papel() -> void:
	var def := {"cast": {"a": "veteran", "b": "newcomer"}}
	var a := _pessoa()
	assert_true(StorySystem.find_cast(sim, def).size() < 2, "ninguém é veterano no primeiro dia")
	sim.clock.date = SimDate.new(2020, 1, 1)
	var b := _pessoa("Bruno Costa")
	var cast := StorySystem.find_cast(sim, def)
	assert_eq([cast.a.id, cast.b.id], [a.id, b.id])


func test_sorteio_abre_uma_cena_e_nao_repete() -> void:
	for i in 6:
		_pessoa("Pessoa %d" % i)
	for i in 5:
		sim.state.stories.next = sim.clock.date.to_iso()
		StorySystem.tick_day(sim)
		assert_eq(sim.state.stories.pending.size(), 1)
		StorySystem.tick_day(sim)
		assert_eq(sim.state.stories.pending.size(), 1, "com uma aberta, não sai outra")
		sim.state.stories.pending.clear()
	assert_eq(sim.state.stories.seen.size(), 5)


func test_nao_comeca_no_tutorial() -> void:
	_pessoa()
	sim.state.tutorial = "vagas"
	sim.state.stories.next = sim.clock.date.to_iso()
	StorySystem.tick_day(sim)
	assert_true(sim.state.stories.pending.is_empty())


func test_escolha_cobra_e_marca_a_volta() -> void:
	var a := _pessoa()
	var moral := float(a.morale)
	var p := _abrir("podcast", {"a": a})
	var custo := StorySystem.cost_of(p, StorySystem.choice_of(sim, "podcast", "treinar"))
	assert_true(custo > 0)
	assert_eq(sim.resolve_story(p.key, "liberar"), "")
	assert_eq(float(a.morale), moral)
	assert_eq(sim.state.stories.later.size(), 1)
	assert_true(str(sim.state.stories.later[0].date) > sim.clock.date.to_iso())
	assert_ne(sim.resolve_story(p.key, "treinar"), "", "já decidida")
	p = _abrir("podcast", {"a": a})
	assert_eq(sim.resolve_story(p.key, "treinar"), "")
	assert_eq(int(sim.state.month_acc.events), custo)


func test_volta_mostra_a_causa_e_muda_a_pessoa() -> void:
	var a := _pessoa()
	var p := _abrir("ensinar", {"a": a, "b": _pessoa("Bia Rocha")})
	sim.resolve_story(p.key, "aceitar")
	var antes := int(a.leadership)
	_voltar(1.0)
	assert_eq(int(a.leadership), mini(100, antes + 8))
	var n: Dictionary = sim.state.stories.news[0]
	assert_true(n.good)
	assert_eq([n.choice_id, n.decided], ["aceitar", sim.clock.date.to_iso()])
	assert_true(n.changes.any(func(c): return "liderança de Ana" in c.text), str(n.changes))


func test_volta_ruim_pode_tirar_alguem_do_lab() -> void:
	var a := _pessoa()
	var p := _abrir("bicicleta", {"a": a})
	sim.resolve_story(p.key, "liberar")
	_voltar(0.0)
	assert_true(sim.state.employees.is_empty())


func test_sem_a_pessoa_a_historia_acaba() -> void:
	var a := _pessoa()
	var p := _abrir("bicicleta", {"a": a})
	sim.resolve_story(p.key, "liberar")
	sim.fire(a.id)
	_voltar(1.0)
	assert_true(sim.state.stories.news.is_empty())
	assert_eq(sim.state.stories.log.back().side, "gone")


func test_chance_segue_o_estado_do_dia() -> void:
	var a := _pessoa()
	var volta: Dictionary = StorySystem.choice_of(sim, "bicicleta", "liberar").later
	a.morale = 20.0
	var baixa := StorySystem.chance_of(sim, volta, _elenco({"a": a}))
	a.morale = 90.0
	var alta := StorySystem.chance_of(sim, volta, _elenco({"a": a}))
	assert_almost_eq(alta - baixa, 70 * 0.006, 0.0001)
	assert_eq(StorySystem.axis_text(volta.chance, _elenco({"a": a})), "moral de Ana")
	assert_eq(StorySystem.stakes(volta, _elenco({"a": a})).leaves, ["Ana"])


func test_lembranca_pesa_na_moral_e_passa() -> void:
	var a := _pessoa()
	var alvo := PeopleSystem.morale_target(sim, a)
	StorySystem.remember(sim, a, "abelhas", -8.0)
	assert_almost_eq(PeopleSystem.morale_target(sim, a), alvo - 8.0, 0.001)
	assert_true(PeopleSystem.morale_parts(sim, a).any(func(x): return x.id == "historia" and x.text == "Abelhas no terraço"))
	sim.clock.date = SimDate.new(2018, 1, 1)
	StorySystem.tick_month(sim)
	assert_true(a.memories.is_empty())


func test_volta_pode_puxar_outra_cena() -> void:
	var p := _abrir("bilhete", {"a": _pessoa()})
	sim.resolve_story(p.key, "rasgar")
	_voltar(0.0)
	assert_eq(sim.state.stories.pending[0].story_id, "segunda_parte")


func test_sem_resposta_vale_a_padrao() -> void:
	var a := _pessoa()
	_abrir("abelhas", {"a": a})
	sim.clock.date = SimDate.new(2017, 3, 1)
	StorySystem.tick_day(sim)
	assert_true(sim.state.stories.pending.is_empty())
	assert_eq(sim.state.stories.log.back().choice_id, "negar")
	assert_eq(int(sim.state.stories.decided), 0)


func test_pesquisa_adianta_sem_concluir() -> void:
	_pessoa()
	sim.enqueue_research("attention")
	var alvo := ResearchSystem.current_target(sim)
	assert_ne(alvo, "")
	assert_true(StorySystem._push_research(sim, 100000.0))
	assert_true(float(sim.state.research_progress[alvo]) < ResearchSystem.cost_of(sim, alvo))
	StorySystem._push_research(sim, -100000.0)
	assert_eq(float(sim.state.research_progress[alvo]), 0.0)


func test_save_no_meio_da_historia() -> void:
	var p := _abrir("bicicleta", {"a": _pessoa()})
	sim.resolve_story(p.key, "um_mes")
	p = _abrir("ensinar", {"a": sim.state.employees[0], "b": _pessoa("Bia Rocha")})
	sim.resolve_story(p.key, "aceitar")
	_abrir("abelhas", {"a": sim.state.employees[0]})
	var volta := Simulation.from_dict(JSON.parse_string(JSON.stringify(sim.to_dict())), data)
	assert_eq(volta.state.stories.pending, sim.state.stories.pending)
	assert_eq(volta.state.stories.later, sim.state.stories.later)
	assert_eq(volta.state.employees[0].memories, sim.state.employees[0].memories)


func test_save_antigo_ganha_a_primeira_historia() -> void:
	var d := sim.to_dict()
	d.state.erase("stories")
	var volta := Simulation.from_dict(d, data)
	assert_true(str(volta.state.stories.next) > volta.clock.date.to_iso())


func test_talento_da_historia_fica_ate_o_prazo() -> void:
	StorySystem._bring_candidate(sim, true)
	var id: String = sim.state.candidates[0].id
	var tem := func(): return sim.state.candidates.any(func(c): return c.id == id)
	PeopleSystem.refresh_candidates(sim)
	assert_true(tem.call(), "a virada do mês não leva quem acabou de chegar")
	sim.advance_months(3)
	assert_false(tem.call(), "depois do prazo a pessoa desiste")


func test_volta_vista_sai_da_fila() -> void:
	sim.state.stories.news.append({"story_id": "gato"})
	assert_eq(sim.read_story("gato"), "")
	assert_true(sim.state.stories.news.is_empty())
	assert_true(sim.read_story("gato") != "", "só dá para ver uma vez")
