extends "res://scenes/audio/waveform_and_record/waveform_drawer.gd"

func cache(stream: AudioStream, target_width_pixels: float = 0.0, target_len: float = 0.0) -> void:
	if not stream:
		printerr(PRINTSTR + "Stream is null!")
		return

	if not aggregate_data_node:
		printerr(PRINTSTR + "aggregate_data_node is null! Please assign a SpectrumAggregate resource first.")
		return

	# 1. Determine target pixel width of the WaveformDrawer Control
	var width: float = target_width_pixels
	if width <= 0.0:
		width = size.x
	if width <= 0.0 and get_parent() is Control:
		width = (get_parent() as Control).size.x
	if width <= 0.0:
		width = 600.0 # Fallback width

	# 2. Account for PIXELSPERFRAME = 3.0
	var target_total_samples: int = maxi(1, int(width / PIXELSPERFRAME))

	# 3. Instantiate offline playback
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	if not playback:
		printerr(PRINTSTR + "Failed to instantiate audio playback!")
		return

	playback.start(0.0)
	
	var clip_len = target_len
	if target_len <= 0.0:
		clip_len = stream.get_length()

	# 4. PASS 1: Decode entire stream into a flat signed PCM buffer
	var raw_pcm: PackedFloat32Array = PackedFloat32Array()
	var chunk_frames: int = 512
	var max_total_frames: int = int(clip_len * AudioServer.get_mix_rate())
	var frames_decoded: int = 0

	while frames_decoded < max_total_frames:
		var frames_to_read: int = mini(chunk_frames, max_total_frames - frames_decoded)
		var buffer: PackedVector2Array = playback.mix_audio(1.0, frames_to_read)
		var buf_size: int = buffer.size()
		
		if buf_size == 0:
			break
			
		for f in range(buf_size):
			var frame: Vector2 = buffer[f]
			# Store signed mono sample to track zero-crossings for pitch
			raw_pcm.append((frame.x + frame.y) * 0.5)
			
		frames_decoded += buf_size

	var total_pcm_samples: int = raw_pcm.size()
	if total_pcm_samples == 0:
		printerr(PRINTSTR + "No audio frames were decoded from stream!")
		return

	# 5. PASS 2: Resample PCM array (RMS Energy + Zero-Crossing Pitch)
	var temp_max: Array[float] = []
	var temp_avg: Array[float] = []
	var temp_pitch: Array[float] = []
	temp_max.resize(target_total_samples)
	temp_avg.resize(target_total_samples)
	temp_pitch.resize(target_total_samples)

	var pcm_per_bin: float = float(total_pcm_samples) / float(target_total_samples)

	for i in range(target_total_samples):
		var start_idx: int = int(i * pcm_per_bin)
		var end_idx: int = mini(total_pcm_samples, int((i + 1) * pcm_per_bin))
		
		var bin_max: float = 0.0
		var rms_sum: float = 0.0
		var zero_crossings: int = 0
		var count: int = 0
		
		var prev_sample: float = raw_pcm[start_idx] if start_idx < total_pcm_samples else 0.0

		for j in range(start_idx, end_idx):
			var sample: float = raw_pcm[j]
			var abs_sample: float = abs(sample)
			
			if abs_sample > bin_max:
				bin_max = abs_sample
			rms_sum += sample * sample
			
			# Count zero crossings (frequency/pitch estimation)
			if (sample >= 0.0 and prev_sample < 0.0) or (sample < 0.0 and prev_sample >= 0.0):
				zero_crossings += 1
			prev_sample = sample
			count += 1

		var bin_count: float = float(maxi(1, count))
		var bin_rms: float = sqrt(rms_sum / bin_count)
		var zcr: float = float(zero_crossings) / bin_count # Zero Crossing Rate (0.0 - 0.5)

		temp_max[i] = bin_max
		temp_avg[i] = bin_rms
		
		# Map Zero-Crossing Rate to pitch range (12 to 50) so Y-position lands near bottom (~450px - ~500px)
		if bin_max > 0.01:
			temp_pitch[i] = clampf(zcr * 110.0 + 12.0, 12.0, 50.0)
		else:
			temp_pitch[i] = 12.0 # Default baseline when silent

	# 6. Populate aggregate_data_node in-place
	aggregate_data_node.size = target_total_samples
	aggregate_data_node.samples_magnitude_maximum.resize(target_total_samples)
	aggregate_data_node.samples_magnitude_average.resize(target_total_samples)
	aggregate_data_node.samples_pitch.resize(target_total_samples)
	aggregate_data_node.sample_index = 0

	var MIN_DB: float = 52.0
	var db_max_percents: Array[float] = []
	var db_avg_percents: Array[float] = []
	db_max_percents.resize(target_total_samples)
	db_avg_percents.resize(target_total_samples)

	var highest_track_percent: float = 0.00001

	for i in range(target_total_samples):
		var db_max: float = linear_to_db(maxf(0.00001, temp_max[i]))
		var db_avg: float = linear_to_db(maxf(0.00001, temp_avg[i]))

		var p_max: float = clampf((MIN_DB + db_max) / MIN_DB, 0.0, 1.0)
		var p_avg: float = clampf((MIN_DB + db_avg) / MIN_DB, 0.0, 1.0)

		p_max = pow(p_max, 1.1)
		p_avg = pow(p_avg, 2.2)

		db_max_percents[i] = p_max
		db_avg_percents[i] = p_avg

		if p_max > highest_track_percent:
			highest_track_percent = p_max

	var scale_factor: float = 0.82 / highest_track_percent

	for i in range(target_total_samples):
		var final_max: float = db_max_percents[i] * scale_factor
		var final_avg: float = db_avg_percents[i] * scale_factor

		aggregate_data_node.samples_magnitude_maximum[i] = int(clampf(final_max * 255.0, 0.0, 255.0))
		aggregate_data_node.samples_magnitude_average[i] = int(clampf(final_avg * 255.0, 0.0, 255.0))
		aggregate_data_node.samples_pitch[i] = int(temp_pitch[i])

	_resize_from_aggregate()
	queue_redraw()

func clear():
	if not aggregate_data_node:
		printerr(PRINTSTR + "aggregate_data_node is null! Please assign a SpectrumAggregate resource first.")
		return
	aggregate_data_node.samples_magnitude_average = []
	aggregate_data_node.samples_magnitude_maximum = []
	aggregate_data_node.samples_pitch = []
	_resize_from_aggregate()
	queue_redraw()
