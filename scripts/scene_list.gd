## Zentrale Szenenliste: Reihenfolge und An/Aus aller Szenen.
## Bearbeiten: SceneChanger-Node auswählen → Liste im Inspector.
@tool
extends Resource

## Ordner, dessen .tscn-Dateien in die Liste eingelesen werden.
@export_dir var folder: String = "res://scenes/environment"
## Alle Szenen in Anzeige-Reihenfolge.
@export var scenes: PackedStringArray = []
## Abgeschaltete Szenen (werden beim Wechseln übersprungen).
@export var disabled: PackedStringArray = []


func enabled_scenes() -> PackedStringArray:
	var result := PackedStringArray()
	for path in scenes:
		if not disabled.has(path) and ResourceLoader.exists(path):
			result.append(path)
	return result


## Startszene = erste aktive Szene, sonst "".
func first() -> String:
	var active := enabled_scenes()
	return "" if active.is_empty() else active[0]


## Nachbar von `current` (step = 1 weiter, -1 zurück), am Ende wird umgebrochen.
func neighbour(current: String, step: int) -> String:
	var active := enabled_scenes()
	if active.is_empty():
		return ""
	var index := active.find(current)
	if index == -1:
		return active[0] if step > 0 else active[-1]
	return active[posmod(index + step, active.size())]


## Gleicht die Liste mit dem Ordner ab: gelöschte raus, neue (aktiv) ans Ende.
func sync_with_folder() -> void:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".tscn"):
			found.append(folder.path_join(file))
	var result := PackedStringArray()
	for path in scenes:
		if found.has(path):
			result.append(path)
	for path in found:
		if not result.has(path):
			result.append(path)
	scenes = result
	var still_disabled := PackedStringArray()
	for path in disabled:
		if result.has(path):
			still_disabled.append(path)
	disabled = still_disabled
