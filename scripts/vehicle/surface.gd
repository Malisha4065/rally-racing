class_name Surface
## Grip properties of everything a tyre can touch.

enum Type { GRAVEL, TARMAC, GRASS, SAND, MUD, SNOW, ICE, PACKED_SAND, PACKED_SNOW, WET_TARMAC }

## Studs bite into ice and snow, but skate a little on tarmac: times the grip.
const STUDS := {Type.PACKED_SNOW: 1.20, Type.SNOW: 1.15, Type.ICE: 1.75, Type.TARMAC: 0.86, Type.WET_TARMAC: 0.90}

## grip: peak friction. slide: grip kept when fully sliding, relative to peak.
## slip_long / slip_lat: slip at which grip peaks. drag: rolling resistance.
const DATA: Array[Dictionary] = [
	{"name": "Gravel", "grip": 0.86, "slide": 0.90, "slip_long": 0.17, "slip_lat": 0.20, "drag": 0.022},
	{"name": "Tarmac", "grip": 1.15, "slide": 0.78, "slip_long": 0.09, "slip_lat": 0.12, "drag": 0.012},
	{"name": "Grass", "grip": 0.58, "slide": 0.88, "slip_long": 0.18, "slip_lat": 0.22, "drag": 0.060},
	{"name": "Sand", "grip": 0.62, "slide": 0.96, "slip_long": 0.28, "slip_lat": 0.30, "drag": 0.090},
	{"name": "Mud", "grip": 0.50, "slide": 0.92, "slip_long": 0.24, "slip_lat": 0.26, "drag": 0.070},
	{"name": "Deep snow", "grip": 0.42, "slide": 0.95, "slip_long": 0.24, "slip_lat": 0.26, "drag": 0.110},
	{"name": "Ice", "grip": 0.20, "slide": 0.78, "slip_long": 0.09, "slip_lat": 0.11, "drag": 0.010},
	{"name": "Packed sand", "grip": 0.74, "slide": 0.95, "slip_long": 0.23, "slip_lat": 0.26, "drag": 0.045},
	{"name": "Packed snow", "grip": 0.44, "slide": 0.92, "slip_long": 0.17, "slip_lat": 0.20, "drag": 0.026},
	{"name": "Wet tarmac", "grip": 0.92, "slide": 0.76, "slip_long": 0.09, "slip_lat": 0.12, "drag": 0.014},
]
