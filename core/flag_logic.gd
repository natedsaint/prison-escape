class_name FlagLogic
extends RefCounted
## The rules for flags, effects and conditions, in one place. GameState uses
## them while playing; StoryExplorer uses them to simulate every run in tools.
## Keeping them shared means the simulation can't drift from the real game.
##
## `helpers` is any object with has(), count(), flag() and seen() methods;
## condition strings call those.


static func evaluate(condition: String, helpers: Object) -> bool:
	if condition.strip_edges().is_empty():
		return true
	var expr := Expression.new()
	if expr.parse(condition) != OK:
		push_error("Bad condition '%s': %s" % [condition, expr.get_error_text()])
		return false
	var result: Variant = expr.execute([], helpers)
	if expr.has_execute_failed():
		push_error("Condition failed to run '%s': %s" % [condition, expr.get_error_text()])
		return false
	return truthy(result)


## Choices on the beat whose conditions pass.
static func visible_choices(beat: Beat, helpers: Object) -> Array[Choice]:
	var out: Array[Choice] = []
	for choice in beat.choices:
		if choice != null and evaluate(choice.condition, helpers):
			out.append(choice)
	return out


## First outcome of the choice whose condition passes (null if none do).
static func pick_outcome(choice: Choice, helpers: Object) -> Outcome:
	for outcome in choice.outcomes:
		if outcome != null and evaluate(outcome.condition, helpers):
			return outcome
	return null


## The value a flag ends up with after an effect. "+N" / "-N" strings add to
## the current count; anything else replaces it.
static func effect_value(flags: Dictionary, key: String, value: Variant) -> Variant:
	if value is String and is_delta(value):
		var n: int = value.substr(1).to_int()
		return count_of(flags, key) + (-n if value.begins_with("-") else n)
	return value


static func is_delta(s: String) -> bool:
	return (s.begins_with("+") or s.begins_with("-")) and s.substr(1).is_valid_int()


static func count_of(flags: Dictionary, key: String) -> int:
	var v: Variant = flags.get(key, 0)
	if v is int:
		return v
	if v is float:
		return int(v)
	return 0


static func truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_STRING, TYPE_STRING_NAME:
			return not String(v).is_empty()
		_:
			return true
