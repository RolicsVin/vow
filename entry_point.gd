## Скрипт: точка входа во всей игре 
## Здесь писать логику, которая должна срабатывать перед игрой 
extends Node


func _ready() -> void:
	# Временно, один раз, после сборки экстеншена:
	#var p = RuntimeProtector.new()
	#var exe_dir = "D:/Godot/vow/bin" # папка с game.exe
	#print("runtime dir hash: ", p.compute_directory_sha256(exe_dir.path_join("python_runtime")))
	
	await $AnimationPlayer.animation_finished
	
	if Core.get_saves():
		# Если сохранения есть
		print("Обнаружены сохранения")
		print(Core.get_saves())
		Core.scene_tools.change_scene("res://scenes/main_menu.tscn")
	else:
		# Если сохранений нет
		print('Сохранений не обнаружено')
		Core.scene_tools.change_scene("res://scenes/settings_game.tscn")
