class_name TestCase
extends RefCounted
## Base mínima de teste unitário, sem dependências externas.
##
## Cada arquivo tests/unit/test_*.gd estende TestCase; cada método que começa
## com "test_" vira um teste. before_each() roda antes de cada um.
## A sintaxe dos asserts segue a do GUT, para facilitar uma migração futura.

var failures: Array[String] = []
var current_test: String = ""


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func fail(message: String) -> void:
	failures.append("%s: %s" % [current_test, message])


func assert_true(value: bool, message: String = "") -> void:
	if not value:
		fail("esperava true. " + message)


func assert_false(value: bool, message: String = "") -> void:
	if value:
		fail("esperava false. " + message)


func assert_eq(got, expected, message: String = "") -> void:
	if typeof(got) != typeof(expected) or got != expected:
		fail("esperava <%s> (%s), veio <%s> (%s). %s" % [expected, type_string(typeof(expected)), got, type_string(typeof(got)), message])


func assert_ne(got, not_expected, message: String = "") -> void:
	if typeof(got) == typeof(not_expected) and got == not_expected:
		fail("não esperava <%s>. %s" % [got, message])


func assert_almost_eq(got: float, expected: float, tolerance: float, message: String = "") -> void:
	if absf(got - expected) > tolerance:
		fail("esperava %f ± %f, veio %f. %s" % [expected, tolerance, got, message])


func assert_not_null(value, message: String = "") -> void:
	if value == null:
		fail("esperava valor não nulo. " + message)


func assert_null(value, message: String = "") -> void:
	if value != null:
		fail("esperava null, veio <%s>. %s" % [value, message])


## Pasta temporária exclusiva deste teste dentro de user://.
func temp_dir() -> String:
	var path := "user://test_tmp".path_join(current_test)
	DirAccess.make_dir_recursive_absolute(path)
	return path
