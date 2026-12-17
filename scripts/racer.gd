class_name Racer
extends Car
## A car in a race. It can drive itself round the track, in a lane of its own.

enum Hands { NOBODY, PLAYER, ITSELF }

const FOLDER := "res://rivals/"
## Each rival's lane, in metres left of the middle, place on the grid behind the
## start line, share of the top speed, and dot on the map.
const GRID: Array[Array] = [
	[-2.8, 4.0, 1.0, Color.DODGER_BLUE],
	[2.8, 4.0, 0.94, Color.LIME_GREEN],
	[0.0, 11.0, 0.97, Color.GOLD],
]
## Speeds for a straight and for a sharp bend, in metres a second.
const FASTEST := 13.0
const SLOWEST := 5.0
const SECONDS_STUCK := 4.0
## Room needed beside and behind another car, in metres.
const ROOM := Vector2(1.8, 3.0)

## The furthest from the middle that a rival steers to pass.
const OUTERMOST := Track.HALF_WIDTH - 1.5

## How many rivals race.
static var count := GRID.size()

var driven_by := Hands.NOBODY

## Every car in the race.
var cars: Array[Car] = []
var lane := 0.0
var pace := 0.9
## How far it has driven since the start line, in metres.
var along := 0.0
## How long it has not moved, in seconds.
var stopped_for := 0.0
var _stuck_for := 0.0


func _physics_process(delta: float) -> void:
	super(delta)
	if driven_by != Hands.ITSELF:
		return
	_follow_track()
	stopped_for = stopped_for + delta if absf(forward_speed()) < 1.0 else 0.0
	if keeps_damage and is_wrecked():
		return
	var is_stuck := is_wrecked() or absf(forward_speed()) < 1.0 or not Track.is_tarmac(global_position)
	_stuck_for = _stuck_for + delta if is_stuck else 0.0
	if _stuck_for >= SECONDS_STUCK:
		_stuck_for = 0.0
		_rejoin()


## Searches only near the last place, as a circuit may cross itself.
func _follow_track() -> void:
	var best := INF
	var from := along
	for i in range(-4, 9):
		var gap := Track.at(from + i * 0.5).origin.distance_squared_to(global_position * Vector3(1, 0, 1))
		if gap < best:
			best = gap
			along = from + i * 0.5


## The fastest a rival goes at a distance past the start line, in metres a second.
static func speed_at(metres: float) -> float:
	var bend := Track.at(metres + 3.0).basis.z.angle_to(Track.at(metres + 13.0).basis.z)
	return lerpf(FASTEST, SLOWEST, minf(bend, 1.0))


func _controls() -> Vector2:
	if driven_by == Hands.NOBODY:
		return Vector2.ZERO
	if driven_by == Hands.PLAYER:
		return super()
	var limit := speed_at(along) * pace
	var left := lane
	for other in cars:
		var there := to_local(other.global_position)
		if other == self or there.z < 0.0 or there.z > ROOM.y + forward_speed() or absf(there.x) > ROOM.x:
			continue
		left = clampf(left - signf(there.x) * ROOM.x, -OUTERMOST, OUTERMOST)
		limit = minf(limit, maxf(other.forward_speed(), 1.5) + maxf(there.z - ROOM.y, 0.0))
	var aim := to_local(Track.at(along + 5.0, left).origin)
	var speed := forward_speed()
	var pedal := 1.0 if speed < limit else -1.0 if speed > limit + 2.0 else 0.0
	return Vector2(pedal, clampf(aim.x / 1.5, -1.0, 1.0))


func _enter_tree() -> void:
	add_to_group(Figure.WATCHED)


## Goes back on the track at the next place with no car on it.
func _rejoin() -> void:
	var is_taken := func(other: Car) -> bool:
		return other != self and other.global_position.distance_to(Track.at(along, lane).origin) < ROOM.y * 2.0
	while cars.any(is_taken):
		along += 1.0
	var spot := Track.at(along, lane)
	if is_wrecked():
		repair()
	place(spot.origin, spot.basis.z)


## The LDraw file of whoever set off in it, or nothing.
func driver_id() -> String:
	for part in _whole.parts:
		if part.spec.role == "driver":
			return part.id
	return ""


func driver_name() -> String:
	return "" if driver_id().is_empty() else DriverDesign.read(driver_id()).name
