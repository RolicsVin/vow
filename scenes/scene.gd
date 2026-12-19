@tool
extends Shorts

signal update

@export var post_processing: ColorRect


func _ready() -> void:
	super._ready()
	$Illustrations.show()
	$MiniGamesRoot.show()
	$ChatRoot/Chat.load_save_on_buffer()
	#$ColorRect.show() # Сломанный шейдер, не включать!


func _on_save_button_pressed() -> void:
	Core.save_data()
	$ChatRoot/Control/HBoxContainer/Menu/GTSound.play()


func update_global_game_state():
	post_processing.update_parameters(Data.post_processing_parameters)
