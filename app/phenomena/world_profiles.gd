extends RefCounted
## New opt-in profiles. Resource sources are donor-compatible, open-system rates;
## negative strength is a sink. Four entries preserve the authored source budget.
## The season modulates supply, not the existence of organisms.
const DATA := {
	"estuary": {"rate": 0.09, "phase": 0.75, "floor": 0.32, "recycle": 0.45,
		"sources": [[0.13, 0.24, 0.85], [0.82, 0.73, 0.95], [0.40, 0.56, 0.35], [0.63, 0.43, -0.60]]},
	"cathedral": {"rate": 0.042, "phase": 1.6, "floor": 0.65, "recycle": 0.35,
		"sources": [[0.24, 0.24, 0.9], [0.76, 0.24, 0.9], [0.50, 0.82, 0.9], [0.50, 0.51, -0.45]]},
	"reef": {"rate": 0.075, "phase": 0.3, "floor": 0.45, "recycle": 0.7,
		"sources": [[0.24, 0.32, 0.85], [0.75, 0.34, 0.85], [0.52, 0.76, 0.8], [0.52, 0.50, -0.7]]},
	"basin": {"rate": 0.055, "phase": 4.1, "floor": 0.04, "recycle": 0.18,
		"sources": [[0.18, 0.22, 0.5], [0.82, 0.78, 0.65], [0.48, 0.67, 0.2], [0.50, 0.50, -0.85]]},
	"orchard": {"rate": 0.12, "phase": 1.1, "floor": 0.30, "recycle": 0.4,
		"sources": [[0.26, 0.28, 0.9], [0.74, 0.72, 0.9], [0.26, 0.72, 0.75], [0.74, 0.28, -0.45]]},
	"expanse": {"rate": 0.035, "phase": 0.0, "floor": 0.20, "recycle": 0.3,
		"sources": [[0.12, 0.50, 0.95], [0.88, 0.50, 0.95], [0.50, 0.18, 0.45], [0.50, 0.82, -0.5]]},
	"marsh": {"rate": 0.18, "phase": 2.0, "floor": 0.45, "recycle": 0.65,
		"sources": [[0.20, 0.65, 0.95], [0.57, 0.35, 0.85], [0.85, 0.65, 0.8], [0.50, 0.65, -0.35]]},
	"archipelago": {"rate": 0.065, "phase": 1.5, "floor": 0.26, "recycle": 0.55,
		"sources": [[0.15, 0.16, 0.7], [0.84, 0.21, 0.85], [0.72, 0.84, 0.9], [0.45, 0.50, -0.9]]}
}
