class_name SaveSystem
extends RefCounted
## Salvar e carregar partidas em JSON, com número de versão e migrações.
##
## Regra: toda vez que o formato do save mudar, suba CURRENT_SAVE_VERSION e
## escreva um passo em _migrate_step() que leve a versão anterior para a nova.
## Assim saves antigos continuam abrindo depois de atualizações do jogo.

const CURRENT_SAVE_VERSION := 34
const SAVE_DIR := "user://saves"
## Espaços de save que o jogador escolhe no menu.
const SLOTS := ["slot1", "slot2", "slot3"]


static func slot_path(slot: String) -> String:
	return SAVE_DIR.path_join("%s.json" % slot)


static func serialize(sim: Simulation) -> Dictionary:
	return {
		"save_version": CURRENT_SAVE_VERSION,
		"game_version": Simulation.game_version(),
		"saved_at": Time.get_datetime_string_from_system(true),
		"sim": sim.to_dict(),
	}


## Texto do save. full_precision: sem ele o Godot grava floats com ~15 dígitos
## e a partida carregada diverge da original depois de alguns meses (a moral de
## alguém fica 1e-13 diferente, um sorteio de demissão muda de lado...).
static func to_text(sim: Simulation) -> String:
	return JSON.stringify(serialize(sim), "\t", true, true)


## Grava de forma atômica: escreve num .tmp e só então troca pelo arquivo
## final. Se o jogo fechar no meio, o save anterior continua inteiro.
## O save anterior também fica como .bak.
static func save_to_file(sim: Simulation, path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_text(sim))
	f.flush()
	var write_err := f.get_error()
	f.close()
	# Se a escrita falhou (ex.: disco cheio), o .tmp pode estar incompleto:
	# descarta e não mexe no save nem no .bak existentes.
	if write_err != OK:
		DirAccess.remove_absolute(tmp)
		return write_err
	if FileAccess.file_exists(path):
		var bak := path + ".bak"
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(path, bak)
	return DirAccess.rename_absolute(tmp, path)


## Devolve {"ok": bool, "sim": Simulation, "error": String}.
static func load_from_file(path: String, data: DataRegistry) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("save não encontrado: %s" % path)
	return load_from_text(FileAccess.get_file_as_string(path), data)


## O que o menu mostra de um save, sem montar a partida: {lab, founder, date,
## cash, saved_at, error}. {} quando não há arquivo.
static func peek(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	var d = json.data if json.parse(FileAccess.get_file_as_string(path)) == OK else null
	if typeof(d) != TYPE_DICTIONARY or not d.get("sim") is Dictionary:
		return {"error": "arquivo corrompido"}
	if int(d.get("save_version", 0)) > CURRENT_SAVE_VERSION:
		return {"error": "salvo por uma versão mais nova do jogo"}
	var state: Dictionary = d.sim.get("state", {})
	return {
		"lab": str(state.get("company_name", "")),
		"founder": str(state.get("founder", {}).get("name", "")),
		"date": str(d.sim.get("clock", {}).get("date", "")),
		"cash": int(state.get("cash", 0)),
		"saved_at": str(d.get("saved_at", "")),
		"error": "",
	}


## Espaço salvo por último entre os que abrem; "" quando não há nenhum.
static func latest_slot() -> String:
	var best := ""
	var when := ""
	for slot in SLOTS:
		var info := peek(slot_path(slot))
		if not info.is_empty() and info.error == "" and (best == "" or info.saved_at > when):
			best = slot
			when = info.saved_at
	return best


static func load_from_text(text: String, data: DataRegistry) -> Dictionary:
	# JSON.new().parse() em vez de JSON.parse_string(): devolve o erro sem
	# poluir o log do motor com um ERROR quando o arquivo está corrompido.
	var json := JSON.new()
	var parsed = json.data if json.parse(text) == OK else null
	if typeof(parsed) != TYPE_DICTIONARY:
		return _fail("arquivo de save corrompido ou não é JSON")
	var migrated := migrate(parsed)
	if not migrated.ok:
		return migrated
	var sim := Simulation.from_dict(migrated.data.get("sim", {}), data)
	if sim == null:
		return _fail("save com dados de simulação inválidos")
	return {"ok": true, "sim": sim, "error": ""}


## Leva um save de qualquer versão antiga até a atual, um passo por vez.
static func migrate(save: Dictionary) -> Dictionary:
	if not save.has("save_version"):
		return _fail("save sem número de versão")
	var version := int(save["save_version"])
	if version > CURRENT_SAVE_VERSION:
		return _fail("save da versão %d, mais nova que a suportada (%d). Atualize o jogo." % [version, CURRENT_SAVE_VERSION])
	if version < 1:
		return _fail("versão de save inválida: %d" % version)
	var d := save.duplicate(true)
	while version < CURRENT_SAVE_VERSION:
		d = _migrate_step(version, d)
		version += 1
		d["save_version"] = version
	return {"ok": true, "data": d, "error": ""}


## Cada passo leva da versão `from_version` para a seguinte.
static func _migrate_step(from_version: int, d: Dictionary) -> Dictionary:
	match from_version:
		1:
			# Fase 0 -> Fase 1. Campos novos do WorldState entram com o valor
			# padrão no from_dict; só o custo fixo mudou de significado: antes
			# era escritório + tudo, agora é recalculado a partir das despesas.
			# Um save da Fase 0 vira uma partida sem rodada seed captada.
			var st: Dictionary = d.get("sim", {}).get("state", {})
			st.erase("monthly_fixed_costs")
		2:
			# Fase 2 -> mercado que amadurece e holofote. Maturidade, holofote e
			# marcos entram zerados pelo from_dict: o save antigo vira uma partida
			# em que ninguém bateu marco ainda. Os marcos que a capacidade já
			# passou são batidos no próximo lançamento, por quem lançar.
			pass
		3:
			# Ritmo base: modelos ganham etapas. Os já treinados e não lançados
			# ficam prontos; um treino em andamento não tem prazo mínimo.
			var st3: Dictionary = d.get("sim", {}).get("state", {})
			for m in st3.get("models", []):
				if not m.has("stage"):
					m["stage"] = "pronto"
			var job: Dictionary = st3.get("training", {})
			if not job.is_empty() and not job.has("min_days"):
				job["min_days"] = 0
				job["days"] = 0
		4:
			# Pesquisa em profundidade: experiência por área e tentativas. Sem
			# "area_xp" o Simulation.from_dict refaz a experiência pelas técnicas
			# já pesquisadas (precisa dos dados, que a migração não vê).
			var st4: Dictionary = d.get("sim", {}).get("state", {})
			if not st4.has("research_attempts"):
				st4["research_attempts"] = {}
		5:
			# Calendário do mundo e eras: sem decisões abertas nem histórico.
			# A era atual sai da data em WorldSystem.ensure_state.
			var st5: Dictionary = d.get("sim", {}).get("state", {})
			for key in ["era_goals"]:
				if not st5.has(key):
					st5[key] = {}
			for key in ["era_history", "pending_events", "event_log"]:
				if not st5.has(key):
					st5[key] = []
			if not st5.has("era_id"):
				st5["era_id"] = ""
			if not st5.has("events_joined"):
				st5["events_joined"] = 0
		6:
			# Reputação com memória: sem histórico, cicatrizes nem manchetes.
			# Os limiares que já valem ligam em silêncio no Simulation.from_dict.
			var st6: Dictionary = d.get("sim", {}).get("state", {})
			for key in ["reputation_log", "reputation_scars", "press"]:
				if not st6.has(key):
					st6[key] = []
		7:
			# Inteligência e relações com rivais: os campos novos de cada rival
			# (intel, relation, history...) entram pelo RivalSystem.ensure_all ao
			# carregar, com inteligência e relação zeradas e histórico vazio.
			pass
		8:
			# Segurança e incidentes: nenhum incidente em aberto nem no histórico.
			var st8: Dictionary = d.get("sim", {}).get("state", {})
			for key in ["pending_incidents", "incident_log"]:
				if not st8.has(key):
					st8[key] = []
			for key in ["last_incident", "model_offline_until"]:
				if not st8.has(key):
					st8[key] = ""
			if not st8.has("incidents_total"):
				st8["incidents_total"] = 0
		9:
			# Compute avançado: sem datacenter nem hardware próprio. O contrato
			# de energia (mercado livre) entra no InfraSystem.ensure_state.
			var st9: Dictionary = d.get("sim", {}).get("state", {})
			for key in ["datacenters", "owned_gpus"]:
				if not st9.has(key):
					st9[key] = []
			if not st9.has("energy"):
				st9["energy"] = {}
		10:
			# Produtos: sem chat, sem contratos enterprise e sem apps. O chat
			# (preço de referência) entra no ProductSystem.ensure_state.
			var st10: Dictionary = d.get("sim", {}).get("state", {})
			for key in ["enterprise_offers", "enterprise_contracts", "enterprise_log"]:
				if not st10.has(key):
					st10[key] = []
			if not st10.has("chat"):
				st10["chat"] = {}
			if not st10.has("api_apps"):
				st10["api_apps"] = 0.0
		11:
			# Pessoas avançado: cultura começa no meio (TalentSystem.ensure_state),
			# sem propostas de rivais. Estrelas antigas ganham habilidade única
			# (TalentSystem.ensure_state).
			var st11: Dictionary = d.get("sim", {}).get("state", {})
			for key in ["culture_log", "poach_offers"]:
				if not st11.has(key):
					st11[key] = []
			if not st11.has("hunt_last"):
				st11["hunt_last"] = {}
			if not st11.has("culture"):
				st11["culture"] = -1.0
			if not st11.has("talent_lost"):
				st11["talent_lost"] = 0
		12:
			# Campus construído pelo jogador: CampusSystem.ensure_state dá ao
			# save antigo o prédio em que a equipe cabe e uma mesa por pessoa.
			var st12: Dictionary = d.get("sim", {}).get("state", {})
			if not st12.has("campus"):
				st12["campus"] = {}
		13:
			# Fundador personalizável: o save antigo segue sem fundador (efeitos
			# neutros) e o jogador cria um na aba Fundador quando quiser.
			var st13: Dictionary = d.get("sim", {}).get("state", {})
			if not st13.has("founder"):
				st13["founder"] = {}
		14:
			# Equipes: nomes, líderes e focos padrão, sem relações formadas. O
			# perfil de cada pessoa é sorteado no TeamSystem.ensure_state.
			var st14: Dictionary = d.get("sim", {}).get("state", {})
			for key in ["teams", "bonds"]:
				if not st14.has(key):
					st14[key] = {}
		15:
			# Projetos e produtos: nada em andamento; todos seguem na equipe.
			var st15: Dictionary = d.get("sim", {}).get("state", {})
			for key in ["projects", "products"]:
				if not st15.has(key):
					st15[key] = []
			if not st15.has("internal"):
				st15["internal"] = {}
		16:
			# Autonomia das equipes: nenhum modelo trabalha no lab. As equipes
			# entram zeradas no AutomationSystem.ensure_state.
			var st16: Dictionary = d.get("sim", {}).get("state", {})
			if not st16.has("automation"):
				st16["automation"] = {}
		17:
			# O fundador ganhou escolha de rosto: quem já existia fica com o primeiro.
			var look: Dictionary = d.get("sim", {}).get("state", {}).get("founder", {}).get("look", {})
			if not look.is_empty() and not look.has("rosto"):
				look["rosto"] = "rosto_redondo"
		18:
			# Vagas: quem já jogava tinha candidatos todo mês, então elas entram
			# abertas para qualquer área.
			var st18: Dictionary = d.get("sim", {}).get("state", {})
			if st18.get("jobs", {}).is_empty():
				st18["jobs"] = {"area": "", "since": str(d.get("sim", {}).get("clock", {}).get("start_date", ""))}
		19:
			# Equipe de Segurança: ninguém nela, nenhuma lacuna e nenhuma auditoria.
			# A equipe entra no TeamSystem.ensure_state e modelo sem `gap` vale zero.
			var auto19: Dictionary = d.get("sim", {}).get("state", {}).get("automation", {})
			auto19.merge({"gap": 0.0, "audit": {}, "last_incident": ""})
		20:
			# Estações de agentes: cada móvel guarda a equipe a que está ligado.
			for it in d.get("sim", {}).get("state", {}).get("campus", {}).get("items", []):
				it["team"] = ""
		21:
			# Tutorial guiado: quem já jogava fica com ele desligado.
			d.get("sim", {}).get("state", {}).get_or_add("tutorial", "")
		22:
			# Laço de autoaperfeiçoamento desligado e nenhum pacto de ritmo.
			var auto22: Dictionary = d.get("sim", {}).get("state", {}).get("automation", {})
			auto22.merge({"loop": {"on": false, "waiting": "", "blind": 0}, "pact": {}})
		23:
			# Logos dos labs: todas são sorteadas no LogoSystem.ensure_state.
			pass
		24:
			# Conquistas: os objetos ganhos (campus.awards) viram conquistas no
			# AchievementSystem.init_silent, que também entrega as que o save já
			# cumpre, sem aviso.
			pass
		25:
			# Datacenter montado à mão: RackSystem.ensure_state põe cada GPU comprada
			# num rack, com refrigeração, e dá data de chegada às compras antigas.
			pass
		26:
			# Fornecedoras: o aluguel antigo vira avulso com a de referência no
			# SupplierSystem.ensure_state, no mesmo preço, sem contratos de dados.
			d.get("sim", {}).get("state", {}).merge({"suppliers": {}, "supply_contracts": []})
		27:
			# Salas do escritório: quem já jogava começa em salão aberto.
			# Save anterior ao campus segue vazio e ganha o prédio no CampusSystem.
			var campus: Dictionary = d.get("sim", {}).get("state", {}).get("campus", {})
			if not campus.is_empty():
				campus["rooms"] = []
		28:
			# Falhas: tudo funcionando e manutenção padrão. Datacenter que estava
			# em obra já abre, porque construir passou a ser na hora. Peças e
			# prédios entram no FaultSystem.ensure_state. O CampusSystem.ensure_state
			# abre todos os espaços do prédio de hoje, para nenhum móvel ficar fora.
			var st28: Dictionary = d.get("sim", {}).get("state", {})
			st28["upkeep"] = {}
			if not st28.get("campus", {}).is_empty():
				st28.campus.merge({"blocks": [], "land": 0, "plot": {}})
		29:
			# Lugares: nenhum terreno fora, e os prédios de hoje ficam no campus
			# (SiteSystem.ensure_state), mesmo que passem do limite da rede.
			d.get("sim", {}).get("state", {})["sites"] = []
		30:
			# Inventário do escritório: ninguém tinha móvel guardado.
			var campus30: Dictionary = d.get("sim", {}).get("state", {}).get("campus", {})
			if not campus30.is_empty():
				campus30["stored"] = []
		31:
			# Histórias inesperadas: a primeira é marcada no StorySystem.ensure_state.
			# Ninguém tem lembranças ainda.
			d.get("sim", {}).get("state", {}).get_or_add("stories", {})
		32:
			# Cenários: toda partida de antes é livre, desde o primeiro dia.
			d.get("sim", {}).get("state", {})["scenario"] = {}
		33:
			# Dinheiro que aperta: nenhuma aposta, atendimento padrão e nenhum rival
			# atrás dos clientes (BetSystem e CustomerSystem completam o resto).
			d.get("sim", {}).get("state", {}).merge({"bets": {}, "customers": {}})
		_:
			push_error("SaveSystem: falta migração da versão %d" % from_version)
	return d


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "sim": null, "data": {}, "error": message}
