class_name Race
extends Node
## A race, from the countdown to the last car home.

const SECONDS_TO_GO := 3.0

## The player's car is first.
var racers: Array[Racer] = []
var laps := 3
## Seconds since the start. Less than nothing while counting down.
var clock := -SECONDS_TO_GO
## The time of each car that has finished, in order.
var times: Dictionary[Racer, float] = {}


func _physics_process(delta: float) -> void:
	var was := clock
	clock += delta
	if was < 0.0 and clock >= 0.0:
		for racer in racers:
			racer.driven_by = Racer.Hands.ITSELF
		racers[0].driven_by = Racer.Hands.PLAYER
	for racer in order():
		if not times.has(racer) and racer.along >= laps * Track.length():
			times[racer] = clock
			racer.driven_by = Racer.Hands.ITSELF


## Every car, the leader first.
func order() -> Array[Racer]:
	var result := times.keys()
	var others := racers.filter(func(racer: Racer) -> bool: return not times.has(racer))
	others.sort_custom(func(a: Racer, b: Racer) -> bool: return a.along > b.along)
	return Array(result + others, TYPE_OBJECT, "VehicleBody3D", Racer)


## Whether everyone who will stand on the podium is home.
func is_podium_full() -> bool:
	return times.size() >= mini(Podium.PLACES.size(), racers.size())
