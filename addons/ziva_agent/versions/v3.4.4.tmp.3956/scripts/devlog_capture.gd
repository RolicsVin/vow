extends Node

const STATE_PATH := "user://ziva/extensions/godot-gamedev/devlog/state.json"
const SEGMENT_SECONDS := 10
const MIX_CHUNK_FRAMES := 512
const MAX_AUDIO_LAG_S := 0.05
const META_SAVE_S := 2.0
const MIN_WINDOW_PX := 16
const RESIZE_SETTLE_MS := 500

var _fps := 30
var _pid := -1
var _pipe: FileAccess
var _audio_pid := -1
var _audio_pipe: FileAccess
var _capture := AudioEffectCapture.new()
var _audio_lost := 0
var _audio_pos := 0
var _audio_frames := 0
var _audio_t0_usec := 0
var _speaker_pairs := AudioServer.get_speaker_mode() + 1
var _writer: Thread
var _queue: Array[Array] = []
var _video_queued := 0
var _last_video: Array = []
var _mutex := Mutex.new()
var _sem := Semaphore.new()
var _stopping := false
var _next_ms := 0.0
var _size := Vector2i.ZERO
var _part := -1
var _settled_ms := 0
var _ffmpeg := ""
var _async := false
var _out := ""
var _meta := {}
var _started_ms := 0
var _meta_failed := false

func _ready() -> void:
	if OS.has_feature("template") or DisplayServer.get_name() == "headless" or not FileAccess.file_exists(STATE_PATH):
		queue_free()
		return
	var state = JSON.parse_string(FileAccess.get_file_as_string(STATE_PATH))
	if typeof(state) != TYPE_DICTIONARY or not state.get("enabled", false) or state.get("paused", false):
		queue_free()
		return
	var dir: String = state.get("recordings", "")
	var ffmpeg: String = state.get("ffmpeg", "")
	if dir.is_empty() or ffmpeg.is_empty():
		push_error("Ziva Devlog: recording is on but %s names no folder or no encoder; this run is not recorded." % STATE_PATH)
		queue_free()
		return
	_async = RenderingServer.get_rendering_device() != null
	_fps = 30 if _async else 15
	var out := dir.path_join("game/%d" % int(Time.get_unix_time_from_system()))
	DirAccess.make_dir_recursive_absolute(out)
	await RenderingServer.frame_post_draw
	while mini(get_window().size.x, get_window().size.y) < MIN_WINDOW_PX:
		await RenderingServer.frame_post_draw
	_out = out
	_ffmpeg = ffmpeg
	_started_ms = Time.get_ticks_msec()
	_meta = {"start_unix": Time.get_unix_time_from_system(), "fps": _fps,
		"segment_s": SEGMENT_SECONDS, "async_readback": _async, "stopped": "none", "pid": OS.get_process_id()}
	if not _start_audio():
		_meta["stopped"] = "encoder_failed"
		_save_meta()
		queue_free()
		return
	_capture.buffer_length = 4.0
	AudioServer.add_bus_effect(0, _capture)
	_writer = Thread.new()
	_writer.start(_write_loop)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	get_viewport().size_changed.connect(func() -> void: _settled_ms = Time.get_ticks_msec() + RESIZE_SETTLE_MS)
	while true:
		var encoder := _pid
		if not _stopping and encoder > 0 and not OS.is_process_running(encoder):
			push_error("Ziva Devlog: the encoder stopped, see %s; recording of this run stopped." % out.path_join("ffmpeg-%d.log" % _part))
			_stop("encoder_failed")
		_save_meta()
		await get_tree().create_timer(META_SAVE_S, true, false, true).timeout

func _save_meta() -> void:
	_meta["ran_s"] = (Time.get_ticks_msec() - _started_ms) / 1000.0
	var file := FileAccess.open(_out.path_join("meta.json"), FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_meta))
	elif not _meta_failed:
		_meta_failed = true
		push_error("Ziva Devlog: cannot write %s (error %d); this run's length and stop reason will be missing or too short." % [_out.path_join("meta.json"), FileAccess.get_open_error()])

func _stop(reason: String) -> void:
	_meta["stopped"] = reason
	_finish()

func _start_video(size: Vector2i) -> bool:
	_pid = 0
	if _pipe:
		_pipe.close()
	_size = size
	_part += 1
	var args := PackedStringArray(["-hide_banner", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba",
		"-s", "%dx%d" % [_size.x, _size.y], "-framerate", str(_fps), "-i", "-", "-an",
		"-vf", "scale='min(1280,iw)':-2", "-c:v", "libopenh264", "-rc_mode", "bitrate", "-b:v", "4M",
		"-pix_fmt", "yuv420p", "-g", str(_fps * 2),
		"-f", "segment", "-segment_time", str(SEGMENT_SECONDS), "-reset_timestamps", "1", "-segment_format", "mp4",
		"-segment_format_options", "movflags=+frag_keyframe+empty_moov+default_base_moof", _out.replace("%", "%%").path_join("seg_%03d%%04d.mp4" % _part)])
	var p := _spawn(_ffmpeg, args, _out.path_join("ffmpeg-%d.log" % _part))
	if p.is_empty():
		push_error("Ziva Devlog: the encoder at %s could not start; recording of this run stopped." % _ffmpeg)
		return false
	_pipe = p["stdio"]
	_pid = p["pid"]
	return true

func _start_audio() -> bool:
	var audio_args := PackedStringArray(["-hide_banner", "-loglevel", "error", "-f", "f64le" if OS.has_feature("double") else "f32le",
		"-ar", str(int(AudioServer.get_mix_rate())), "-ac", "2", "-i", "-", "-c:a", "aac", "-b:a", "160k",
		"-f", "mp4", "-frag_duration", "1000000", "-movflags", "+delay_moov+default_base_moof", _out.path_join("audio.mp4")])
	var a := _spawn(_ffmpeg, audio_args, _out.path_join("ffmpeg-audio.log"))
	if a.is_empty():
		push_error("Ziva Devlog: the encoder at %s could not start, so this run is not recorded." % _ffmpeg)
		return false
	_audio_pipe = a["stdio"]
	_audio_pid = a["pid"]
	return true

func _spawn(ffmpeg: String, args: PackedStringArray, report: String) -> Dictionary:
	OS.set_environment("FFREPORT", "file=%s:level=24" % report.replace("%", "%%").replace("\\", "/").replace(":", "\\:"))
	var p := OS.execute_with_pipe(ffmpeg, args)
	OS.unset_environment("FFREPORT")
	return p

func _write_loop() -> void:
	while true:
		_sem.wait()
		_mutex.lock()
		if _queue.is_empty():
			_mutex.unlock()
			if _stopping:
				return
			continue
		var item: Array = _queue.pop_front()
		var copies: int = item[2]
		if item[0] == null:
			_video_queued -= 1
		_mutex.unlock()
		if item[0] == null and item[3] != _size and not _start_video(item[3]):
			_stop.call_deferred("encoder_failed")
			return
		var pipe: FileAccess = item[0] if item[0] else _pipe
		for i in copies:
			pipe.store_buffer(item[1])

func _enqueue(buf: PackedByteArray, size: Vector2i, copies: int) -> void:
	if _stopping:
		return
	if buf.size() != size.x * size.y * 4:
		push_error("Ziva Devlog: a %s frame has %d bytes instead of %d, which cannot be recorded (HDR 2D does this); recording of this run stopped." % [size, buf.size(), size.x * size.y * 4])
		_stop.call_deferred("pixel_format")
		return
	_mutex.lock()
	if _video_queued < 8:
		_last_video = [null, buf, copies, size]
		_queue.push_back(_last_video)
		_video_queued += 1
		_sem.post()
	else:
		_last_video[2] += copies
	_mutex.unlock()

func _enqueue_audio() -> void:
	var lost := _capture.get_discarded_frames() - _audio_lost
	_audio_lost += lost
	var frames := _capture.get_buffer(_capture.get_frames_available())
	var front := PackedVector2Array()
	var i := 0
	while i < frames.size():
		var end := mini(frames.size(), i + MIX_CHUNK_FRAMES - _audio_pos % MIX_CHUNK_FRAMES)
		if (_audio_pos / MIX_CHUNK_FRAMES) % _speaker_pairs == 0:
			front.append_array(frames.slice(i, end))
		_audio_pos += end - i
		i = end
	_audio_pos += lost
	_audio_frames += front.size()
	var mix_rate := AudioServer.get_mix_rate()
	var behind := int((Time.get_ticks_usec() - _audio_t0_usec) * mix_rate / 1000000.0) - _audio_frames
	if behind > mix_rate * MAX_AUDIO_LAG_S:
		front.resize(front.size() + behind)
		_audio_frames += behind
	if front.is_empty():
		return
	var buf := front.to_byte_array()
	_mutex.lock()
	_queue.push_back([_audio_pipe, buf, 1])
	_sem.post()
	_mutex.unlock()

func _on_post_draw() -> void:
	var now := Time.get_ticks_msec()
	if _next_ms == 0.0:
		_next_ms = now
		AudioServer.lock()
		_capture.clear_buffer()
		_audio_lost = _capture.get_discarded_frames()
		_audio_t0_usec = Time.get_ticks_usec()
		AudioServer.unlock()
	_enqueue_audio()
	if now < _next_ms or (now < _settled_ms and _last_video.is_empty()):
		return
	var ticks := int((now - _next_ms) / (1000.0 / _fps)) + 1
	_next_ms += ticks * (1000.0 / _fps)
	if now < _settled_ms:
		_enqueue(_last_video[1], _last_video[3], ticks)
		return
	var tex := get_viewport().get_texture()
	if _async:
		var texture := RenderingServer.texture_get_rd_texture(tex.get_rid())
		var format := RenderingServer.get_rendering_device().texture_get_format(texture)
		RenderingServer.get_rendering_device().texture_get_data_async(texture, 0,
			_enqueue.bind(Vector2i(format.width, format.height), ticks))
	else:
		var img := tex.get_image()
		img.convert(Image.FORMAT_RGBA8)
		_enqueue(img.get_data(), img.get_size(), ticks)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_finish()

func _exit_tree() -> void:
	if not _meta.is_empty():
		_save_meta()
	_finish()

func _finish() -> void:
	if _writer == null or _stopping:
		return
	_stopping = true
	if RenderingServer.frame_post_draw.is_connected(_on_post_draw):
		RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _capture:
			AudioServer.remove_bus_effect(0, i)
			break
	_sem.post()
	_writer.wait_to_finish()
	if _pipe:
		_pipe.close()
	_audio_pipe.close()
	var deadline := Time.get_ticks_msec() + 3000
	while ((_pid > 0 and OS.is_process_running(_pid)) or OS.is_process_running(_audio_pid)) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(20)
