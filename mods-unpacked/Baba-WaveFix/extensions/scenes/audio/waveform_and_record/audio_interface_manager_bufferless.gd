extends "res://scenes/audio/waveform_and_record/audio_interface_manager_bufferless.gd"

func _set_interface_state(value: INTERFACE_STATE) -> void :
	match value:
		INTERFACE_STATE.FIRST:
			clear_mic()
		INTERFACE_STATE.IDLE:
			cache_vclip()
			cache_mic()
	
	super(value)

func cache_vclip():
	var vclip = $"/root/World/PrimaryCapsule/DubMode/Visuals/MarginWaveform/WaveformContainer/MarginContainer/WaveformDisplay/WaveformViewport/HBoxContainer/BlackBackground/WaveformDrawerVclip"
	vclip.cache(audio_player_vclip.stream)

func cache_mic():
	var plmic = $"/root/World/PrimaryCapsule/DubMode/Visuals/MarginWaveform/WaveformContainer/MarginContainer/WaveformDisplay/WaveformViewport/HBoxContainer/BlackBackground/WaveformDrawerPlmic"
	plmic.cache(audio_player_pecho.stream, 0.0, audio_player_vclip.stream.get_length())

func clear_mic():
	var plmic = $"/root/World/PrimaryCapsule/DubMode/Visuals/MarginWaveform/WaveformContainer/MarginContainer/WaveformDisplay/WaveformViewport/HBoxContainer/BlackBackground/WaveformDrawerPlmic"
	plmic.clear()
	audio_player_pecho.stream = null
