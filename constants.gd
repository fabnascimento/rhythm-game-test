extends Node

## Shared constants used by road generator and car controller.
## CRITICAL: Both systems must use the same ROAD_SPEED value.

const ROAD_SPEED: float = 30.0       # World units per second of song time
const ROAD_WIDTH: float = 6.0        # Lane width in world units
const LANE_HALF_WIDTH: float = 2.0   # Max lateral steering offset
const MIN_SEGMENT_TIME: float = 0.1  # Merge drum hits closer than this (seconds)
const TURN_ANGLE_DEG: float = 45.0   # Degrees to turn on each drum hit
const SMOOTHING_FACTOR: float = 0.4  # Bezier handle pull (0=sharp, 1=very smooth)
