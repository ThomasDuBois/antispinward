extends RefCounted
## Per-tick movement tuning that abilities may adjust (see Ability.modify_move). PlayerCtl resets it
## every tick, so nothing sticks. Add fields here as new ideas need them (drag, slope response, a
## power budget...), and read them where the movement rules apply them.

var speed_mult := 1.0       # target ground speed
var accel_mult := 1.0       # ground acceleration
var traction_mult := 1.0    # friction grip
var jump_mult := 1.0        # jump delta-v
