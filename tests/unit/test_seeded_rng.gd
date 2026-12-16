extends TestCase


func _sequence(rng: RandomNumberGenerator, n: int) -> Array:
	var out := []
	for i in n:
		out.append(rng.randi())
	return out


func test_mesma_seed_mesma_sequencia() -> void:
	var a := SeededRng.new(42)
	var b := SeededRng.new(42)
	assert_eq(_sequence(a.stream("market"), 20), _sequence(b.stream("market"), 20))


func test_seeds_diferentes_divergem() -> void:
	var a := SeededRng.new(42)
	var b := SeededRng.new(43)
	assert_ne(_sequence(a.stream("market"), 5), _sequence(b.stream("market"), 5))


func test_streams_sao_independentes() -> void:
	# Consumir o stream "people" não pode alterar o stream "market".
	var a := SeededRng.new(7)
	var b := SeededRng.new(7)
	_sequence(a.stream("people"), 1000)
	assert_eq(_sequence(a.stream("market"), 10), _sequence(b.stream("market"), 10))


func test_hash_estavel_entre_versoes() -> void:
	# Valores de referência do FNV-1a 32 bits. Se mudarem, seeds antigas quebram.
	assert_eq(SeededRng.fnv1a_32(""), 0x811C9DC5)
	assert_eq(SeededRng.fnv1a_32("a"), 0xE40C292C)


func test_estado_sobrevive_ao_save() -> void:
	var a := SeededRng.new(123)
	_sequence(a.stream("events"), 57)
	var json_text := JSON.stringify(a.to_dict())
	var b := SeededRng.from_dict(JSON.parse_string(json_text))
	assert_eq(_sequence(b.stream("events"), 20), _sequence(a.stream("events"), 20))


func test_seed_fica_no_intervalo() -> void:
	assert_eq(SeededRng.new(-5).master_seed, 0)
	assert_eq(SeededRng.new(SeededRng.MAX_SEED + 10).master_seed, SeededRng.MAX_SEED)
	var r := SeededRng.random_seed()
	assert_true(r >= 0 and r <= SeededRng.MAX_SEED)
