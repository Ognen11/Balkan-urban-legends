extends RefCounted
## What each of his movement clips is made for. Measured from the clips themselves (drekavac.glb):
##   speed    metres a second at which its feet stand still on the ground, for a body of scale 1
##   feet     when each foot stands, as [from, how long], in parts of the clip. "hands" the same on all fours
##   middle   where under him a limb passes the middle of its stand, metres ahead of his centre
##   stride   how far his steps may be shortened and lengthened before the legs go slower or faster instead
##   slowest  never played slower than this, so that a slow step is a short one and not a slow-motion one

const TABLE := {
	&"Walk": {speed = 1.1667, loop = true, stride = Vector2(0.55, 1.22), slowest = 0.5,
		feet = {L = [[0.009, 0.287], [0.509, 0.287]], R = [[0.264, 0.305], [0.764, 0.305]]}, middle = {L = 0.15, R = 0.10}},
	&"Limp": {speed = 1.1667, loop = true, stride = Vector2(0.55, 1.2), slowest = 0.5,
		feet = {L = [[0.009, 0.301], [0.491, 0.311]], R = [[0.241, 0.292], [0.722, 0.311]]}, middle = {L = 0.06, R = 0.06}},
	&"Trot": {speed = 2.6667, loop = true, stride = Vector2(0.7, 1.2), slowest = 0.6,
		feet = {L = [[0.019, 0.28], [0.519, 0.28]], R = [[0.25, 0.3], [0.75, 0.3]]}, middle = {L = 0.11, R = 0.07}},
	&"Run": {speed = 5.6667, loop = true, stride = Vector2(0.7, 1.2), slowest = 0.6,
		feet = {L = [[0.021, 0.158], [0.521, 0.158]], R = [[0.271, 0.158], [0.771, 0.158]]}, middle = {L = -0.12, R = -0.16}},
	&"Gallop": {speed = 5.6667, loop = true, stride = Vector2(0.62, 1.2), slowest = 0.55,
		feet = {L = [[0.0, 0.265]], R = [[0.11, 0.265]]}, hands = {L = [[0.60, 0.265]], R = [[0.47, 0.265]]},
		middle = {L = -0.44, R = -0.52}, middle_hands = {L = 0.09, R = 0.14}},
	&"Recoil": {speed = -0.9583, loop = true, stride = Vector2(0.4, 1.25), slowest = 0.75,
		feet = {L = [[0.008, 0.202], [0.333, 0.217], [0.674, 0.224]], R = [[0.167, 0.202], [0.5, 0.232], [0.833, 0.217]]},
		middle = {L = 0.27, R = 0.17}},
	&"Drag": {speed = 2.5, loop = true, stride = Vector2(0.5, 1.2), slowest = 0.6,
		feet = {L = [[0.02, 0.29], [0.5, 0.29]], R = [[0.26, 0.275], [0.74, 0.29]]}, middle = {L = 0.06, R = 0.04}},
	# Standing: a foot stands whenever it is down.
	&"Idle": {speed = 0.0, loop = true},
	&"Watch": {speed = 0.0, loop = true},
	&"Search": {speed = 0.0, loop = true, on_hands = true},
	&"Alert": {speed = 0.0, loop = false},
	&"Scream": {speed = 0.0, loop = false},
	&"Strike": {speed = 0.0, loop = false},
}

## The clip that stands in when a model does not have the wanted one.
const STAND_IN := {&"Watch": &"Idle", &"Search": &"Idle", &"Alert": &"Idle", &"Strike": &"Idle",
	&"Limp": &"Walk", &"Trot": &"Walk", &"Run": &"Walk", &"Gallop": &"Walk", &"Recoil": &"Walk", &"Drag": &"Walk"}

## In the strike clip: he has coiled up, and the claws have come all the way through.
const STRIKE_COIL := 0.53
const STRIKE_REACH := 0.68        # the claws arrive: from here on he can hit
const STRIKE_THROUGH := 1.25
const STRIKE_LENGTH := 2.6


## Seconds in which one clip gives way to the next.
static func blend(from: StringName, to: StringName) -> float:
	match to:
		&"Alert":
			return 0.10
		&"Strike", &"Recoil":
			return 0.14
		&"Scream":
			return 0.15
		&"Run":
			return 0.12 if from == &"Strike" else 0.25
		&"Gallop":
			return 0.24
		&"Search":
			return 0.55
	return 0.4 if from == &"Gallop" or from == &"Search" else 0.32
