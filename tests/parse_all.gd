extends SceneTree
## Быстрая проверка, что все скрипты читаются.
func _init() -> void:
	var todo: Array[String] = ["res://scripts", "res://tests"]
	while not todo.is_empty():
		var d: String = todo.pop_back()
		for s in DirAccess.get_directories_at(d): todo.append(d + "/" + s)
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"): load(d + "/" + f)
	quit()
