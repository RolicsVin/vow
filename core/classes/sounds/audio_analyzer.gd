class_name AudioAnalyzer
extends RefCounted


static func analyze(
	stream: AudioStream,
	bar_count: int
) -> PackedFloat32Array:

	var peaks := PackedFloat32Array()
	peaks.resize(bar_count)

	if stream == null or bar_count <= 0:
		return peaks

	var playback := stream.instantiate_playback()
	var sample_rate := AudioServer.get_mix_rate()
	var total_frames := int(stream.get_length() * sample_rate)

	if total_frames <= 0:
		return peaks

	var max_peak := 0.0

	playback.start()

	for i in range(bar_count):
		var start := int(float(i) * total_frames / bar_count)
		var end := int(float(i + 1) * total_frames / bar_count)

		var remaining := end - start
		var peak := 0.0

		while remaining > 0:
			var amount := mini(remaining, 4096)
			var frames := playback.mix_audio(1.0, amount)

			for frame in frames:
				peak = maxf(
					peak,
					maxf(absf(frame.x), absf(frame.y))
				)

			remaining -= amount

		peaks[i] = peak
		max_peak = maxf(max_peak, peak)

	playback.stop()

	# Нормализация громкости.
	if max_peak > 0.0:
		for i in range(bar_count):
			peaks[i] /= max_peak

	return peaks
