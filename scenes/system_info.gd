## Скрипт для отображения технической информации
extends Control



func _ready() -> void:
	hide()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("system_info"):
		visible = not visible
	if visible:
		var data = Core.collect_information()
		var graphic = data['graphic']
		var hardware = data['hardware']
		var perfomance = data['perfomance']
		
		# graphic
		$Control/ScrollContainer/VBoxContainer/resolution_width.text = 'resolution_width: ' + str(graphic['resolution_width'])
		$Control/ScrollContainer/VBoxContainer/resolution_height.text = 'resolution_height: ' + str(graphic['resolution_height'])
		$Control/ScrollContainer/VBoxContainer/fullscreen.text = 'fullscreen: ' + str(graphic['fullscreen'])
		$Control/ScrollContainer/VBoxContainer/vsync.text = 'vsync: ' + str(graphic['vsync'])
		$Control/ScrollContainer/VBoxContainer/shaders_quality.text = 'shaders_quality: ' + str(graphic['shaders_quality'])
		$Control/ScrollContainer/VBoxContainer/particle_quality.text = 'particle_quality: ' + str(graphic['particle_quality'])
		
		# hardware
		$Control/ScrollContainer/VBoxContainer/cpu_name.text = 'cpu_name: ' + str(hardware['cpu_name'])
		$Control/ScrollContainer/VBoxContainer/gpu_name.text = 'gpu_name: ' + str(hardware['gpu_name'])
		$Control/ScrollContainer/VBoxContainer/ram_mb.text = 'ram_mb: ' + str(hardware['ram_mb'])
		$Control/ScrollContainer/VBoxContainer/vram_mb.text = 'vram_mb: ' + str(hardware['vram_mb'])
		$Control/ScrollContainer/VBoxContainer/os_name.text = 'os_name: ' + str(hardware['os_name'])
		$Control/ScrollContainer/VBoxContainer/os_architecture.text = 'os_architecture: ' + str(hardware['os_architecture'])
		$Control/ScrollContainer/VBoxContainer/gpu_driver.text = 'gpu_driver: ' + str(hardware['gpu_driver'])
		$Control/ScrollContainer/VBoxContainer/screen_width.text = 'screen_width: ' + str(hardware['screen_width'])
		$Control/ScrollContainer/VBoxContainer/screen_height.text = 'screen_height: ' + str(hardware['screen_height'])
		
		# perfomance
		$Control/ScrollContainer/VBoxContainer/fps_average.text = 'fps_average: ' + str(perfomance['fps_average'])
		$Control/ScrollContainer/VBoxContainer/fps_min.text = 'fps_min: ' + str(perfomance['fps_min'])
		$Control/ScrollContainer/VBoxContainer/fps_max.text = 'fps_max: ' + str(perfomance['fps_max'])
		$Control/ScrollContainer/VBoxContainer/curent_fps.text = 'fps_current: ' + str(Engine.get_frames_per_second())
