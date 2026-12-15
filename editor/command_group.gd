class_name CommandGroup
extends Command
## Several commands as one undo step: applied in order, reverted in reverse.

var commands: Array[Command] = []
var _label: String


func _init(parts: Array[Command], what: String) -> void:
	commands = parts
	_label = what


func apply() -> void:
	for command: Command in commands:
		command.apply()


func revert() -> void:
	for at: int in range(commands.size() - 1, -1, -1):
		commands[at].revert()


func weight() -> int:
	var total: int = 0
	for command: Command in commands:
		total += command.weight()
	return total


func label() -> String:
	return _label


## The layer-list change among the parts, or null.
func layers_command() -> LayersCommand:
	for command: Command in commands:
		if command is LayersCommand:
			return command as LayersCommand
	return null
