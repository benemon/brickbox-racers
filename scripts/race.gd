class_name Race
extends Node
## A race, from the countdown to the last car home.

const SECONDS_TO_GO := 3.0
## A rival that has not moved for this long is out, if wrecks are.
const SECONDS_STOPPED := 10.0

## The players' cars are first.
var racers: Array[Racer] = []
var players := 1
var laps := 3
## Whether a wrecked car is out of the race.
var is_mean := false
## Whether the last car driving wins.
var is_derby := false
## Seconds since the start. Less than nothing while counting down.
var clock := -SECONDS_TO_GO
## The time of each car that has finished, in order.
var times: Dictionary[Racer, float] = {}
## When each car went out, in order.
var outs: Dictionary[Racer, float] = {}


func _physics_process(delta: float) -> void:
	var was := clock
	clock += delta
	if was < 0.0 and clock >= 0.0:
		for racer in racers:
			racer.driven_by = Racer.Hands.ITSELF
		for i in players:
			racers[i].driven_by = Racer.Hands.PLAYER
	for racer in _still_racing():
		if not is_derby and racer.along >= laps * Track.length():
			times[racer] = clock
			racer.driven_by = Racer.Hands.ITSELF
		elif is_derby and outs.size() == racers.size() - 1:
			# The last two may fail together, and one of them has to win.
			break
		elif is_mean and (racer.is_wrecked() or (racer.stopped_for >= SECONDS_STOPPED
				and (is_derby or racer.driven_by == Racer.Hands.ITSELF))):
			outs[racer] = clock
			racer.driven_by = Racer.Hands.NOBODY
	if is_derby and times.is_empty() and _still_racing().size() == 1 and clock >= 0.0:
		var winner := _still_racing()[0]
		times[winner] = clock
		winner.driven_by = Racer.Hands.NOBODY


## Every car, the leader first. Those that are out come last, the first to go at the end.
func order() -> Array[Racer]:
	var result := times.keys() + _still_racing()
	var gone := outs.keys()
	gone.reverse()
	return Array(result + gone, TYPE_OBJECT, "VehicleBody3D", Racer)


## Whether everyone who will stand on the podium is home.
func is_podium_full() -> bool:
	return not times.is_empty() and times.size() >= mini(Podium.PLACES.size(), racers.size() - outs.size())


## The cars on the track that have not finished, the leader first.
func _still_racing() -> Array[Racer]:
	var result := racers.filter(func(racer: Racer) -> bool: return not times.has(racer) and not outs.has(racer))
	result.sort_custom(func(a: Racer, b: Racer) -> bool: return a.along > b.along)
	return result
