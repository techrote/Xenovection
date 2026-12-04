extends RefCounted
## Authored synthetic phenomena. Existing source identities and 25 compositions
## retain their order. These recipes use the same bus, graph and scene store.
const Graph = preload("res://core/synth_graph.gd")
const Examples = preload("res://core/synth_examples.gd")
const IDS := ["vortex_lattice", "atmospheric_river", "pressure_garden", "dendritic_tide",
	"glass_mycelium", "signal_prairie", "colony_front", "spectral_reef",
	"optical_bloom", "fog_skeleton", "defect_loom", "luminous_estuary",
	"estuary_succession", "membrane_cathedral", "spectral_reefs", "dormant_basin", "vortex_orchard", "breathing_expanse", "lantern_marsh", "scar_archipelago"]
const MACROS := {
	"storm": [0.35, 0.0, 1.0], "flow": [0.8, 0.0, 2.0], "growth": [0.65, 0.0, 1.0],
	"density": [0.5, 0.0, 1.0], "memory": [0.72, 0.0, 1.0], "coupling": [0.65, 0.0, 1.0],
	"tension": [0.45, 0.0, 1.0], "refraction": [0.45, 0.0, 1.0],
	"temperature": [0.45, 0.0, 1.0], "decay": [0.25, 0.0, 1.0], "chaos": [0.25, 0.0, 1.0]
}


static func _recipe(id: String, title: String, note: String, field: Dictionary, living: Dictionary,
		optical: Dictionary, macros: Dictionary, camera: Array = [19.0, 0.24, 0.17]) -> Dictionary:
	return {"id": "phenomena_" + id, "stable_id": "phenomena." + id, "title": title,
		"description": note, "category": "phenomena", "density": 48, "materialisation": "none",
		"filament": {"enabled": false}, "optical": {"enabled": false, "sky_visible": false},
		"modulation": true, "distance": camera[0], "yaw": camera[1], "pitch": camera[2],
		"phenomena": {"id": id, "seed": 19473 + IDS.find(id) * 271, "tier": 1,
			"field": field, "living": living, "optical": optical, "macros": macros}}


static func _patch(index: int, recipe: Dictionary) -> Dictionary:
	var patch := Graph.blank(index, recipe.stable_id)
	patch.bpm = 84.0
	patch.xy = ["FLOW", "STORM"]
	patch.sources = [
		Examples.node("weather", "sine", {"clock": "displacement", "rate": 0.035}),
		Examples.node("tide", "sine", {"clock": "filament", "rate": 0.075, "phase": 0.22}),
		Examples.node("light", "triangle", {"clock": "normal", "rate": 0.045}),
		Examples.node("FLOW", "manual"), Examples.node("STORM", "manual"),
		Examples.node("GROWTH", "manual"), Examples.node("MEMORY", "manual"),
		Examples.node("strike", "envelope", {"rate": 1.0, "param": 0.16})]
	patch.routes = [
		Examples.route("slow-weather", "weather", "phenomena.storm", 0.12),
		Examples.route("tidal-flow", "tide", "phenomena.flow", 0.2),
		Examples.route("optical-breath", "light", "phenomena.refraction", 0.15),
		Examples.route("perform-flow", "FLOW", "phenomena.flow", 0.8),
		Examples.route("perform-storm", "STORM", "phenomena.storm", 0.4),
		Examples.route("perform-growth", "GROWTH", "phenomena.growth", 0.4),
		Examples.route("perform-memory", "MEMORY", "phenomena.memory", 0.3),
		Examples.route("strike-excitation", "strike", "phenomena.storm", 0.45),
		Examples.route("strike-coupling", "strike", "phenomena.coupling", 0.25)]
	return patch


static func all(offset: int = 25) -> Array:
	var result: Array = [
		_recipe("vortex_lattice", "Vortex Lattice", "Orbiting cores entrain a fine tidal skeleton; disturb their shared pressure field.",
			{"kind": 0, "line_count": 144, "line_width": 0.58, "opacity": 0.8}, {},
			{"volume_mode": 1, "film": false, "volume": true, "volume_gain": 0.4},
			{"storm": 0.35, "flow": 0.8, "density": 0.45}, [10.5, 0.30, 0.23]),
		_recipe("atmospheric_river", "Atmospheric River", "Long transported fronts carry light through layered weather; carve a wake and watch it close.",
			{"kind": 1, "line_count": 80, "line_width": 0.42, "opacity": 0.52}, {},
			{"volume_mode": 0, "film": false, "volume": true, "volume_gain": 0.65},
			{"flow": 1.0, "storm": 0.45, "density": 0.55, "memory": 0.6}, [20.0, 0.15, 0.20]),
		_recipe("pressure_garden", "Pressure Garden", "Pressure bends a living membrane; organisms deposit scars and optical history beneath the weather.",
			{"kind": 2, "line_count": 92, "opacity": 0.6},
			{"mode": "glass_mycelium", "film": 0.18, "height": 0.8, "warmup_ticks": 120},
			{"form": 1, "volume_mode": 2, "film": false, "volume": true, "volume_gain": 0.32},
			{"storm": 0.55, "tension": 0.65, "coupling": 0.8, "density": 0.4}, [20.5, 0.25, 0.30]),
		_recipe("dendritic_tide", "Dendritic Tide", "Resource-fed branching records each tide; plant new tips and cut persistent scars.",
			{"kind": 1, "line_count": 48, "opacity": 0.22},
			{"mode": "dendritic_tide", "film": 0.08, "height": 1.7, "warmup_ticks": 300}, {},
			{"growth": 0.8, "memory": 0.9, "density": 0.65, "flow": 0.45}, [14.0, 0.14, 0.25]),
		_recipe("glass_mycelium", "Glass Mycelium", "Branching colonies accrete translucent films; actual deposition changes their spectral response.",
			{"kind": 0, "line_count": 48, "opacity": 0.18},
			{"mode": "glass_mycelium", "film": 0.33, "height": 1.2, "warmup_ticks": 240, "material_style": 1},
			{"form": 1, "volume_mode": 2, "film": false, "volume": false, "opacity": 0.22},
			{"growth": 0.6, "refraction": 0.7, "memory": 0.92, "storm": 0.12}, [14.5, 0.34, 0.22]),
		_recipe("signal_prairie", "Signal Prairie · LAB", "Excitable fronts cross a fine-stem landscape; a local strike leaves a refractory wake.",
			{"kind": 3, "line_count": 60, "opacity": 0.25},
			{"mode": "signal_prairie", "film": 0.12, "height": 1.8, "warmup_ticks": 30}, {},
			{"storm": 0.6, "growth": 0.45, "coupling": 0.85, "flow": 0.4}, [13.5, 0.12, 0.23]),
		_recipe("colony_front", "Colony Front", "Competing seeded populations build optical territories; place resources to redirect succession.",
			{"kind": 1, "line_count": 32, "opacity": 0.15},
			{"mode": "colony_front", "film": 0.3, "height": 1.3, "warmup_ticks": 240}, {},
			{"growth": 0.75, "density": 0.45, "temperature": 0.75, "coupling": 0.7}, [14.0, 0.1, 0.12]),
		_recipe("spectral_reef", "Spectral Reef", "Living branches thicken spectral matter while coherent weather reveals the gaps between them.",
			{"kind": 2, "line_count": 48, "opacity": 0.25},
			{"mode": "dendritic_tide", "film": 0.68, "height": 2.0, "warmup_ticks": 300, "material_style": 2},
			{"form": 1, "volume_mode": 2, "film": false, "volume": true, "opacity": 0.25, "volume_gain": 0.32},
			{"growth": 0.65, "refraction": 0.8, "coupling": 0.9, "memory": 0.85}, [15.5, 0.40, 0.27]),
		_recipe("optical_bloom", "Optical Bloom", "A folded spectral film accretes, relaxes and reforms around local disturbances.",
			{"kind": 0, "line_count": 72, "opacity": 0.45}, {},
			{"form": 0, "film": true, "volume": true, "opacity": 0.52, "volume_gain": 0.3},
			{"refraction": 0.8, "growth": 0.7, "flow": 0.45, "density": 0.45}, [13.5, 0.48, 0.26]),
		_recipe("fog_skeleton", "Fog Skeleton", "A bounded atmospheric volume reveals otherwise invisible vortices around subpixel filaments.",
			{"kind": 0, "line_count": 72, "line_width": 0.42, "opacity": 0.35}, {},
			{"volume_mode": 1, "film": false, "volume": true, "volume_gain": 1.2},
			{"density": 0.75, "storm": 0.2, "memory": 0.75, "coupling": 0.9}, [14.5, -0.32, 0.18]),
		_recipe("defect_loom", "Defect Loom · LAB", "Paired phase defects twist a continuous interference sheet; disturb one side and watch the scar propagate.",
			{"kind": 3, "line_count": 144, "line_width": 0.5, "opacity": 0.65}, {},
			{"form": 2, "film": true, "volume": false, "opacity": 0.36},
			{"chaos": 0.75, "tension": 0.75, "refraction": 0.8, "storm": 0.35}, [15.0, 0.15, 0.17]),
		_recipe("luminous_estuary", "Luminous Estuary", "Wind carries resources; dormant lineages recolonize fertile vacant habitat. Accretions impede local transport.",
			{"kind": 1, "line_count": 80, "line_width": 0.45, "opacity": 0.28},
			{"mode": "colony_front", "film": 0.22, "height": 1.5, "warmup_ticks": 180, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 0, "film": false, "volume": true, "opacity": 0.2, "volume_gain": 0.40, "adaptive_sampling": true},
			{"coupling": 0.95, "flow": 1.2, "growth": 0.65, "memory": 0.82, "density": 0.6}, [16.0, 0.35, 0.27]),
		_recipe("estuary_succession", "Luminous Estuary · Succession", "Seasonal currents redistribute finite local resources; competing lineages and decaying deposits shape the next population.",
			{"kind": 1, "line_count": 64, "line_width": 0.42, "opacity": 0.23, "palette": [0.21,0.78,0.71]},
			{"mode": "colony_front", "world_profile": "estuary", "film": 0.28, "height": 1.6, "warmup_ticks": 90, "material_style": 1, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 0, "film": false, "volume": true, "volume_gain": 0.29, "adaptive_sampling": true},
			{"coupling": 0.95, "flow": 1.15, "growth": 0.62, "density": 0.65, "memory": 0.85, "decay": 0.35, "storm": 0.24}, [17,0.3,0.23]),
		_recipe("membrane_cathedral", "Membrane Cathedral", "Branching and mobile lineages form deposit-gated glass lamellae around a central resource sink.",
			{"kind": 2, "line_count": 48, "line_width": 0.42, "opacity": 0.23, "palette": [0.43,0.65,0.98]},
			{"mode": "glass_mycelium", "world_profile": "cathedral", "film": 0.49, "height": 2.25, "warmup_ticks": 90, "material_style": 1, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 2, "film": false, "volume": true, "volume_gain": 0.29, "adaptive_sampling": true},
			{"coupling": 0.72, "flow": 0.55, "growth": 0.78, "density": 0.72, "memory": 0.95, "decay": 0.2, "storm": 0.24}, [17,0.46,0.33]),
		_recipe("spectral_reefs", "Spectral Reefs", "Three resource islands feed mineral accretion; scarcity and recycling alter surviving branches.",
			{"kind": 2, "line_count": 48, "line_width": 0.42, "opacity": 0.23, "palette": [0.95,0.68,0.28]},
			{"mode": "colony_front", "world_profile": "reef", "film": 0.6, "height": 2.15, "warmup_ticks": 90, "material_style": 2, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 2, "film": false, "volume": true, "volume_gain": 0.29, "adaptive_sampling": true},
			{"coupling": 0.82, "flow": 0.68, "growth": 0.7, "density": 0.66, "memory": 0.92, "decay": 0.32, "storm": 0.24}, [16,-0.35,0.28]),
		_recipe("dormant_basin", "Dormant Basin", "A long adverse season and a central sink test dormancy; extinction and failure to return remain possible.",
			{"kind": 0, "line_count": 48, "line_width": 0.42, "opacity": 0.23, "palette": [0.38,0.43,0.77]},
			{"mode": "colony_front", "world_profile": "basin", "film": 0.29, "height": 1.1, "warmup_ticks": 90, "material_style": 3, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 1, "film": false, "volume": true, "volume_gain": 0.29, "adaptive_sampling": true},
			{"coupling": 0.68, "flow": 0.4, "growth": 0.58, "density": 0.4, "memory": 0.94, "decay": 0.3, "storm": 0.24}, [18,0.16,0.36]),
		_recipe("vortex_orchard", "Vortex Orchard", "Opposed resource islands and rotational winds move signals and resource gradients that guide persistent branches.",
			{"kind": 0, "line_count": 48, "line_width": 0.42, "opacity": 0.23, "palette": [0.62,0.88,0.34]},
			{"mode": "dendritic_tide", "world_profile": "orchard", "film": 0.23, "height": 1.85, "warmup_ticks": 90, "material_style": 1, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 1, "film": false, "volume": true, "volume_gain": 0.29, "adaptive_sampling": true},
			{"coupling": 0.98, "flow": 1.4, "growth": 0.79, "density": 0.62, "memory": 0.81, "decay": 0.25, "storm": 0.24}, [16,0.28,0.3]),
		_recipe("breathing_expanse", "The Breathing Expanse", "Very slow supply cycles and evolving deposition modulate a broad atmospheric volume.",
			{"kind": 1, "line_count": 64, "line_width": 0.42, "opacity": 0.23, "palette": [0.39,0.66,0.95]},
			{"mode": "glass_mycelium", "world_profile": "expanse", "film": 0.22, "height": 1.15, "warmup_ticks": 90, "material_style": 3, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 0, "film": false, "volume": true, "volume_gain": 0.65, "adaptive_sampling": true},
			{"coupling": 0.92, "flow": 0.92, "growth": 0.61, "density": 0.78, "memory": 0.91, "decay": 0.18, "storm": 0.24}, [21,-0.25,0.2]),
		_recipe("lantern_marsh", "Lantern Marsh", "Excitable populations and resource-gated luminous films respond to propagated signals and a quicker supply cycle.",
			{"kind": 3, "line_count": 48, "line_width": 0.42, "opacity": 0.23, "palette": [0.91,0.52,0.25]},
			{"mode": "signal_prairie", "world_profile": "marsh", "film": 0.35, "height": 1.6, "warmup_ticks": 90, "material_style": 3, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 1, "film": false, "volume": true, "volume_gain": 0.29, "adaptive_sampling": true},
			{"coupling": 0.88, "flow": 0.7, "growth": 0.57, "density": 0.64, "memory": 0.78, "decay": 0.42, "storm": 0.68}, [15.5,0.22,0.22]),
		_recipe("scar_archipelago", "Scar Archipelago", "Separated fertile islands surround a sink; sparse transport, persistent scars and decay shape patchy succession.",
			{"kind": 1, "line_count": 64, "line_width": 0.42, "opacity": 0.23, "palette": [0.41,0.8,0.64]},
			{"mode": "colony_front", "world_profile": "archipelago", "film": 0.42, "height": 1.7, "warmup_ticks": 90, "material_style": 2, "recovery": true, "habitat_feedback": true},
			{"volume_mode": 0, "film": false, "volume": true, "volume_gain": 0.29, "adaptive_sampling": true},
			{"coupling": 0.55, "flow": 0.36, "growth": 0.68, "density": 0.5, "memory": 0.88, "decay": 0.52, "storm": 0.24}, [19,-0.36,0.24])
	]
	for i in range(result.size()):
		result[i].synth_patch = _patch(offset + i, result[i])
	return result
