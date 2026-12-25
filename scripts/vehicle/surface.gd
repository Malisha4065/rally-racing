class_name Surface
## Grip properties of everything a tyre can touch.

enum Type { GRAVEL, TARMAC, GRASS, SAND, MUD, SNOW, ICE, PACKED_SAND }

## grip: peak friction. slide: grip kept when fully sliding, relative to peak.
## slip_long / slip_lat: slip at which grip peaks. drag: rolling resistance.
const DATA: Array[Dictionary] = [
	{"name": "Gravel", "grip": 0.86, "slide": 0.90, "slip_long": 0.17, "slip_lat": 0.20, "drag": 0.022},
	{"name": "Tarmac", "grip": 1.15, "slide": 0.78, "slip_long": 0.09, "slip_lat": 0.12, "drag": 0.012},
	{"name": "Grass", "grip": 0.58, "slide": 0.88, "slip_long": 0.18, "slip_lat": 0.22, "drag": 0.060},
	{"name": "Sand", "grip": 0.62, "slide": 0.96, "slip_long": 0.28, "slip_lat": 0.30, "drag": 0.090},
	{"name": "Mud", "grip": 0.50, "slide": 0.92, "slip_long": 0.24, "slip_lat": 0.26, "drag": 0.070},
	{"name": "Snow", "grip": 0.48, "slide": 0.90, "slip_long": 0.16, "slip_lat": 0.20, "drag": 0.035},
	{"name": "Ice", "grip": 0.26, "slide": 0.75, "slip_long": 0.08, "slip_lat": 0.10, "drag": 0.010},
	{"name": "Packed sand", "grip": 0.74, "slide": 0.95, "slip_long": 0.23, "slip_lat": 0.26, "drag": 0.045},
]
