class_name SceneTools extends Node

var visible_scene = preload("res://assets/scripts/visible_scene.tscn")


func get_scene_path() -> String: ## Выдаст путь до текущей сцены.
	return get_tree().current_scene.scene_file_path


func change_scene(scene_path: String):
	var scene = visible_scene.instantiate()
	scene.hidding = false
	get_tree().current_scene.add_child(scene)
	await get_tree().create_timer(3).timeout
	get_tree().change_scene_to_file(scene_path)


func _reload_current_scene() -> void: ## Перезапустит текущую сцену.
	get_tree().change_scene_to_file(get_scene_path())
