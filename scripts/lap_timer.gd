class_name LapTimer
extends RefCounted
## Times laps. A lap counts if the car touched the tarmac in every sector, in order.

## Seconds. Zero until there is one; INF for a last lap that did not count.
var current := 0.0
var last := 0.0
var best := 0.0
## How many laps have counted.
var count := 0
## How far it has driven since the start line, in metres. It stops at a missed corner,
## and a lap that does not count adds nothing.
var progress := 0.0

var _running := false
## The sector to touch next. Sector 0 begins at the start line.
var _next := 0
var _was_in := 0


## Returns whether this step finished a lap that counts.
func step(where: Vector3, delta: float) -> bool:
	if _running:
		current += delta
	var along := Track.along(where)
	var sector := Track.sector(along)
	var finished := _touch(sector, where)
	if _running and sector == posmod(_next - 1, Track.SECTORS):
		progress = count * Track.length() + along
	return finished


func _touch(sector: int, where: Vector3) -> bool:
	var crossed_line := _was_in == Track.SECTORS - 1 and sector == 0
	_was_in = sector
	if crossed_line and _next != 0:
		# Only rolling back over the line has no lap to lose.
		if _next > 1:
			last = INF
		_running = false
		_next = 0
	if sector != _next or not Track.is_tarmac(where):
		return false
	_next = (_next + 1) % Track.SECTORS
	if sector != 0:
		return false
	var finished := _running
	if finished:
		count += 1
		last = current
		best = last if best == 0.0 else minf(best, last)
	_running = true
	current = 0.0
	return finished
