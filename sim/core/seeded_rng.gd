class_name SeededRng
extends RefCounted
## Números aleatórios reproduzíveis: uma seed por partida e um "stream"
## independente por sistema (mercado, candidatos, eventos...).
##
## Por que streams? Com um gerador único, adicionar uma chamada aleatória no
## sistema de pessoas mudaria todos os sorteios do mercado dali em diante, e a
## mesma seed deixaria de reproduzir a mesma partida. Com streams, cada sistema
## consome a própria sequência.
##
## Uso: GameState.sim.rng.stream("market").randf()

## Seeds ficam entre 0 e 2^31-1: cabem num int de 32 bits, são fáceis de
## digitar e deixam espaço para derivar a seed de cada stream sem overflow.
const MAX_SEED := 2147483647

var master_seed: int
var _streams: Dictionary = {}  # String -> RandomNumberGenerator


func _init(p_seed: int = 0) -> void:
	master_seed = clampi(p_seed, 0, MAX_SEED)


static func random_seed() -> int:
	var r := RandomNumberGenerator.new()
	r.randomize()
	return r.randi_range(0, MAX_SEED)


func stream(stream_name: String) -> RandomNumberGenerator:
	if not _streams.has(stream_name):
		var r := RandomNumberGenerator.new()
		r.seed = derive_seed(master_seed, stream_name)
		_streams[stream_name] = r
	return _streams[stream_name]


## Seed do stream = seed da partida nos 32 bits altos + hash do nome nos baixos.
## Usamos FNV-1a próprio, e não hash() do Godot, porque hash() não tem garantia
## de ficar igual entre versões do motor, e isso quebraria seeds antigas.
static func derive_seed(p_master: int, stream_name: String) -> int:
	return (p_master << 32) | fnv1a_32(stream_name)


static func fnv1a_32(text: String) -> int:
	var h := 0x811C9DC5
	for b in text.to_utf8_buffer():
		h = h ^ b
		h = (h * 0x01000193) & 0xFFFFFFFF
	return h


## O estado de cada stream é um inteiro de 64 bits. JSON guarda números como
## double (53 bits de precisão), então salvamos como texto para não perder bits.
func to_dict() -> Dictionary:
	var states := {}
	for stream_name in _streams:
		states[stream_name] = str(_streams[stream_name].state)
	return {"master_seed": master_seed, "streams": states}


static func from_dict(d: Dictionary) -> SeededRng:
	var rng := SeededRng.new(int(d.get("master_seed", 0)))
	var states: Dictionary = d.get("streams", {})
	for stream_name in states:
		rng.stream(stream_name).state = str(states[stream_name]).to_int()
	return rng
