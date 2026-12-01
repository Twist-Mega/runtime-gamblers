extends Node
## Open holdem_tests.tscn and press F6 to run all suites using this Godot build.

const SUITES := [
	{"script": "res://tests/holdem/test_holdem_npc.gd", "log": "holdem-tests.log"},
	{"script": "res://tests/holdem/test_holdem_wallet.gd", "log": "holdem-wallet-tests.log"},
	{"script": "res://tests/holdem/test_holdem_world.gd", "log": "holdem-world-tests.log"},
]


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	for suite in SUITES:
		var output: Array = []
		var arguments := PackedStringArray([
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", ProjectSettings.globalize_path("res://.godot/" + suite.log),
			"--script", suite.script,
		])
		var exit_code := OS.execute(OS.get_executable_path(), arguments, output, true, false)
		for chunk in output:
			print(String(chunk).strip_edges())
		if exit_code != 0:
			failed = true
			push_error("Hold'em suite failed: %s" % suite.script)
	print("Hold'em tests: %s." % ("FAILED" if failed else "ALL SUITES PASSED"))
	get_tree().quit(1 if failed else 0)
