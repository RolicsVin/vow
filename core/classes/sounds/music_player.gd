class_name MusicPlayer
extends Control

signal track_started
signal track_finished
signal playback_paused
signal playback_resumed

@export var music: AudioStream
@export var waveform: MusicWaveform
@export var autoplay := false

var audio := AudioStreamPlayer.new()


func _ready() -> void:
	add_child(audio)

	audio.finished.connect(_on_finished)

	if waveform:
		waveform.seek_requested.connect(_on_seek_requested)

	if music:
		load_music(music)

		if autoplay:
			play()


func _process(_delta: float) -> void:
	if not audio.playing or audio.stream_paused:
		return

	if waveform == null or audio.stream == null:
		return

	var duration := audio.stream.get_length()

	if duration > 0.0:
		waveform.set_progress(
			audio.get_playback_position() / duration
		)


func load_music(stream: AudioStream) -> void:
	stop()

	music = stream
	audio.stream = stream

	if stream == null:
		return

	if waveform:
		var peaks := AudioAnalyzer.analyze(
			stream,
			waveform.bar_count
		)

		waveform.set_peaks(peaks)
		waveform.set_progress(0.0)


func play() -> void:
	if audio.stream == null:
		return

	if audio.stream_paused:
		audio.stream_paused = false
		playback_resumed.emit()
	else:
		audio.play()
		track_started.emit()


func pause() -> void:
	if not audio.playing:
		return

	audio.stream_paused = true
	playback_paused.emit()


func stop() -> void:
	audio.stop()
	audio.stream_paused = false

	if waveform:
		waveform.set_progress(0.0)


func toggle() -> void:
	if audio.playing and not audio.stream_paused:
		pause()
	else:
		play()


func seek(time: float) -> void:
	if audio.stream == null:
		return

	var duration := audio.stream.get_length()

	if duration <= 0.0:
		return

	time = clampf(time, 0.0, duration)

	audio.seek(time)

	if waveform:
		waveform.set_progress(time / duration)


func set_volume(value: float) -> void:
	audio.volume_db = linear_to_db(
		clampf(value, 0.0001, 1.0)
	)


func get_playback_position() -> float:
	return audio.get_playback_position()


func get_duration() -> float:
	if audio.stream:
		return audio.stream.get_length()

	return 0.0


func _on_seek_requested(ratio: float) -> void:
	seek(ratio * get_duration())


func _on_finished() -> void:
	if waveform:
		waveform.set_progress(1.0)

	track_finished.emit()
