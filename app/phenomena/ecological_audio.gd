extends RefCounted
## Deterministic 30 Hz observation -> 24 kHz stereo PCM mapping.
## No access to the audio device, render clock, RNG or simulation writes.
const SAMPLE_RATE := 24000
const BLOCK := 800
const PEAK_LIMIT := 0.20
var phase_a := 0.0
var phase_b := 0.0
var phase_c := 0.0
var frequency := 55.0
var harmonic := 110.0
var weather_frequency := 40.0
var life_level := 0.0
var weather_level := 0.0
var event_level := 0.0
var output_gain := 0.0
var stereo_pan := 0.0

static func unit(value: Variant) -> float:
	if not (value is float or value is int) or not is_finite(float(value)):
		return 0.0
	return clampf(float(value), 0.0, 1.0)

func render(observation: Dictionary, gain: float) -> PackedVector2Array:
	var population := unit(observation.get("population", 0.0))
	var resource := unit(observation.get("resource", 0.0))
	var growth := unit(observation.get("growth", 0.0))
	var excitation := unit(observation.get("excitation", 0.0))
	var weather := unit(observation.get("weather", 0.0))
	var optical := unit(observation.get("optical", 0.0))
	var flux := unit(observation.get("flux", 0.0))
	var territory := unit(observation.get("territory", 0.0))
	var pan_target := unit(observation.get("pan", 0.5)) * 2.0 - 1.0
	event_level = maxf(event_level, unit(observation.get("events", 0.0)))
	var wanted_frequency := 55.0 + 165.0 * resource
	var wanted_harmonic := wanted_frequency * (1.5 + 0.5 * growth)
	var wanted_weather := 40.0 + 120.0 * weather
	var wanted_life_level := population * (0.3 + 0.7 * excitation)
	var wanted_weather_level := 0.6 * weather + 0.4 * flux
	var wanted_gain := unit(gain)
	var samples := PackedVector2Array()
	samples.resize(BLOCK)
	for i in range(BLOCK):
		# ~14 ms one-pole smoothing, fixed sample rate, bounded exponential event tail.
		frequency = lerpf(frequency, wanted_frequency, 0.003)
		harmonic = lerpf(harmonic, wanted_harmonic, 0.003)
		weather_frequency = lerpf(weather_frequency, wanted_weather, 0.003)
		life_level = lerpf(life_level, wanted_life_level, 0.003)
		weather_level = lerpf(weather_level, wanted_weather_level, 0.003)
		output_gain = lerpf(output_gain, wanted_gain, 0.003)
		stereo_pan = lerpf(stereo_pan, pan_target, 0.003)
		event_level *= 0.9993
		phase_a = fposmod(phase_a + TAU * frequency / SAMPLE_RATE, TAU)
		phase_b = fposmod(phase_b + TAU * harmonic / SAMPLE_RATE, TAU)
		phase_c = fposmod(phase_c + TAU * weather_frequency / SAMPLE_RATE, TAU)
		var bed := sin(phase_a) * life_level * 0.07
		var upper := sin(phase_b + 0.5 * sin(phase_c)) * life_level * (0.015 + 0.025 * optical)
		var air := (sin(phase_c) + 0.25 * sin(phase_c * 2.0)) * weather_level * 0.025
		var pulse := sin(phase_b * 2.0) * event_level * (0.02 + 0.02 * territory)
		var sample_value := (bed + upper + air + pulse) * output_gain
		samples[i] = Vector2(clampf(sample_value * (0.8 - 0.2 * stereo_pan), -PEAK_LIMIT, PEAK_LIMIT),
			clampf(sample_value * (0.8 + 0.2 * stereo_pan), -PEAK_LIMIT, PEAK_LIMIT))
	return samples
