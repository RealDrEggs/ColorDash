extends CharacterBody2D
class_name PlayerRoot

const PLAYER_GROUP: StringName = &"players"

#region State IDs

const StNormal: int = 0
const StClimb: int = 1
const StDash: int = 2
# 3 was StVine (removed; see branch mechanic/vine-swing). Not reused so IDs stay stable.
const StSwim: int = 4
const StTether: int = 5

#endregion

#region References

@export_group("References")

@export var player_visual: PlayerArt
@export var respawn_point: Node2D

#endregion

#region Run

@export_group("Run")

@export var MaxRun: float = 90.0
@export var RunAccel: float = 1000.0
@export var RunReduce: float = 400.0

@export_subgroup("Controller Run")
## The stick's tilt controls normal running speed. Keyboard input remains full speed.
@export_range(0.0, 0.95, 0.01) var JoystickRunDeadzone := 0.20
## Speed used immediately outside the deadzone. Leave at 0 for fully proportional run.
@export_range(0.0, 1.0, 0.01) var JoystickMinimumRun := 0.0
@export_subgroup("")

@export_subgroup("Ice Traction")
@export_range(0.1, 4.0, 0.01) var IceSpeedMultiplier := 1.52
@export_range(0.0, 0.25, 0.01) var IceLandingMemory := 0.10
@export_range(1, 1000, 1) var IceAcceleration := 900.0
@export_range(1, 1000, 1) var IceCoastDeceleration := 22.0
@export_range(1, 1000, 1) var IceSkidBraking := 220.0
@export_subgroup("")

@export var AirMult: float = 0.65

#endregion

#region Fall

@export_group("Fall")

@export var MaxFall: float = 160.0
@export var Gravity: float = 900.0
@export var HalfGravThreshold: float = 40.0

@export var FastMaxFall: float = 240.0
@export var FastMaxAccel: float = 300.0

#endregion

#region Jump

@export_group("Jump")

@export var JumpGraceTime: float = 0.1
@export var JumpSpeed: float = -105.0
@export var JumpHBoost: float = 40.0
@export var VarJumpTime: float = 0.2
@export var CeilingVarJumpGrace: float = 0.05
@export var UpwardCornerCorrection: int = 4

#endregion

#region Bounce

@export_group("Bounce")

@export var BounceSpeed: float = -140.0
@export var BounceVarJumpTime: float = 0.2
@export var BounceAutoJumpTime: float = 0.1

@export_subgroup("Super Bounce")

@export var SuperBounceSpeed: float = -185.0
@export var SuperBounceVarJumpTime: float = 0.2
@export var SuperBounceAutoJumpTime: float = 0.0

@export_subgroup("Side Bounce")

@export var SideBounceHSpeed: float = 240.0
@export var SideBounceVSpeed: float = -140.0
@export var SideBounceVarJumpTime: float = 0.2
@export var SideBounceAutoJumpTime: float = 0.0
@export var SideBounceForceTime: float = 0.3

#endregion

#region Super Jump

@export_group("Super Jump")

@export var SuperJumpH: float = 260.0
@export var DuckSuperJumpXMult: float = 1.25
@export var DuckSuperJumpYMult: float = 0.5

#endregion

#region Wall Jump

@export_group("Wall Jump")

@export var WallJumpCheckDist: int = 3
@export var WallJumpForceTime: float = 0.16
@export var WallJumpHSpeed: float = 130.0
@export var WallSpeedRetentionTime: float = 0.06

@export_subgroup("Wall Slide")

@export var WallSlideStartMax: float = 20.0
@export var WallSlideTime: float = 1.2

@export_subgroup("Super Wall Jump")

@export var SuperWallJumpSpeed: float = -160.0
@export var SuperWallJumpVarTime: float = 0.25
@export var SuperWallJumpForceTime: float = 0.2
@export var SuperWallJumpH: float = 170.0

#endregion

#region Hyper Wall Jump

@export_group("Hyper Wall Jump")
@export var HyperWallJumpSpeed: float = -190.0
@export var HyperWallJumpH: float = 70.0
@export var HyperWallJumpVarTime: float = 0.22
@export var HyperWallJumpForceTime: float = 0.12

#endregion

#region Climb

@export_group("Climb")

@export var ClimbInfiniteStamina: bool = true

@export var ClimbMaxStamina: float = 110.0
@export var ClimbTiredThreshold: float = 20.0

@export var ClimbCheckDist: int = 2
@export var ClimbUpCheckDist: int = 2
@export var ClimbNoMoveTime: float = 0.1

@export var ClimbUpSpeed: float = -45.0
@export var ClimbDownSpeed: float = 80.0
@export var ClimbSlipSpeed: float = 30.0
@export var ClimbAccel: float = 900.0

@export var ClimbGrabYMult: float = 0.2

@export var ClimbUpCost: float = 100.0 / 2.2

@export var ClimbStillCost: float = 100.0 / 10.0

@export var ClimbJumpCost: float = 110.0 / 4.0

@export_subgroup("Climb Jump")

@export var ClimbJumpBoostTime: float = 0.2

@export_subgroup("Ledge Hop")

@export var ClimbHopY: float = -120.0
@export var ClimbHopX: float = 100.0
@export var ClimbHopForceTime: float = 0.2

#endregion

#region Dash

@export_group("Dash")

@export var MaxDashes: int = 1
@export var DashSpeed: float = 240.0
@export var EndDashSpeed: float = 160.0
@export var EndDashUpMult: float = 0.75
@export var DashTime: float = 0.1
@export var DashCooldown: float = 0.2
@export var DashRefillCooldown: float = 0.1
@export_range(0.0, 0.15, 0.005) var WavedashJumpGrace: float = 0.06

@export_group("Wavedash Jump")
@export var WavedashJumpH: float = 270.0
@export_range(0.1, 1.0, 0.01) var WavedashJumpYMult: float = 0.9
@export var DashCornerCorrection: int = 4
@export var DashVFloorSnapDist: int = 3
## Feet this far under a one-way platform's top still land on it.
@export_range(0, 8) var OneWayCatchHeight: int = 4
## Same, during a sideways dash.
@export_range(0, 8) var OneWayDashCatchHeight: int = 6
@export var DashAttackTime: float = 0.3
@export var DodgeSlideSpeedMult: float = 1.2

@export_range(0.0, 0.2, 0.005) var DashHitstopTime: float = 0.05

#endregion

#region Tether

@export_group("Tether")

## Speed along the circle every orbit settles to (px/s).
@export var TetherOrbitSpeed: float = 120.0

## How fast a slow orbit speeds up to TetherOrbitSpeed (px/s per second).
@export var TetherAccel: float = 700.0

## How fast a fast orbit slows down to TetherOrbitSpeed (px/s per second).
## Lower = big entry speed (supers, hypers, ultras) carries into the swing longer.
@export var TetherOverspeedDecel: float = 200.0

## Hard cap on the speed carried into the swing. Your whole incoming speed is
## redirected along the circle, up to this.
@export var TetherMaxEntrySpeed: float = 1000.0

## Orbits never get tighter than this (px), even if attached near the centre.
@export var TetherMinRadius: float = 12.0

## On: Jump lets go of the tether. Off: Jump is ignored while tethered and
## only swapping colour (or dashing) lets go.
@export var TetherJumpReleases: bool = true

## What Dash does while tethered.
## BREAK_OUT: let go and do a normal dash.
## SPEED_UP: stay tethered, spend the dash, orbit gets a burst of speed.
## IGNORE: nothing happens.
@export_enum("BREAK_OUT", "SPEED_UP", "IGNORE") var TetherDashMode: int = 0

## Speed added to the orbit by a SPEED_UP dash (px/s). It eases back to
## TetherOrbitSpeed at TetherAccel, so lower TetherAccel = longer burst.
@export var TetherDashBoost: float = 160.0

## Extra upward speed when jumping off (added to the normal jump speed).
@export var TetherJumpBoostY: float = -40.0

## Horizontal exit speed cap when leaving the tether below DashSpeed.
## At or above DashSpeed (ZOOM release) there is no cap: you leave at the
## full swing speed. 0 = never cap.
@export var TetherExitMaxX: float = 180.0

## Jump boost when releasing faster than TetherOrbitSpeed (FAST and ZOOM
## releases). TetherJumpBoostY is used at normal orbit speed.
@export var TetherFastJumpBoostY: float = -60.0

## After leaving an anchor it can't re-grab you for this long (s).
## Swapping colour away and back clears it, so a re-grab can be deliberate.
@export var TetherRegrabLockTime: float = 1.0

## For this long after attaching (s), held direction picks the swing direction,
## like pushing on a lever: right while below the anchor = swing underneath,
## right while above = swing over. 0 = momentum alone decides.
@export var TetherDirectionGraceTime: float = 0.12

## Box that has to touch an anchor's ring to grab it (px), standing on the
## player's feet. Sized to the drawn character. Only the tether uses it: walls
## and deaths keep their own smaller boxes.
@export var TetherCatchBox: Vector2 = Vector2(12, 14)

## After a colour swap lets go, swapping back within this long (s) re-grabs the
## same anchor even if you have drifted out of its ring. 0 = off.
@export var TetherRecatchTime: float = 0.35

## How far outside the ring that re-grab still reaches (px).
@export var TetherRecatchMargin: float = 24.0

## Grabbed from outside the ring: how fast the orbit reels in to it (px/s).
@export var TetherReelSpeed: float = 160.0

## COLOR_SPIN tethers: how long a wall holds you, sweating, before the tether
## lets go (s). Swap colour in that time to swing back the other way.
@export var TetherWallHoldTime: float = 0.5

#endregion

#region Launch

@export_group("Launch")

@export var LaunchedBoostCheckSpeedSq: float = 100.0 * 100.0

@export var LaunchedJumpCheckSpeedSq: float = 220.0 * 220.0

#endregion

#region Environment

@export_group("Environment")

@export var SpacePhysicsMult: float = 0.6

@export_group("Swim")
@export var SwimEntryYMult: float = 0.5
@export var SwimMaxRise: float = -60.0
@export var SwimMax: float = 80.0
@export var SwimUnderwaterMax: float = 60.0
@export var SwimAccel: float = 600.0
@export var SwimReduce: float = 400.0
@export var SwimDashSpeedMult: float = 0.75

@export_group("Environment")
@export var InSpace: bool = false
@export var InCold: bool = false
@export var InWater: bool = false

#endregion

@export_group("Forgiveness")
@export_range(0.0, 0.25, 0.005) var JumpBufferTime: float = 0.1
@export_range(0.0, 0.25, 0.005) var DashBufferTime: float = 0.1
@export_range(1, 4, 1) var WallSlideCheckDist: int = 1
## Keeps ordinary ledge coyote time, but prevents a ground-started dash from
## carrying its grace window far into open air.
@export var DashOffLedgeCancelsCoyote: bool = true
## On: a dash that starts in the air can only super/hyper jump if it is
## touching the floor. Coyote time alone (walked off a ledge, colour-block
## exit, swing grazing the floor) no longer counts. Off: Celeste rules, where
## an air dash inside coyote time can still super jump.
@export var SuperJumpNeedsGround: bool = true

@export_group("Ducking")
@export_range(1.0, 11.0, 1.0) var DuckHeight: float = 6.0
@export var DuckFriction: float = 500.0

@export_group("Platform Momentum")
@export var LiftXCap: float = 250.0
@export var LiftYCap: float = -130.0
@export_range(0.0, 0.25, 0.005) var LiftSpeedGraceTime: float = 0.1

#region Runtime

var movement: PlayerMovement = PlayerMovement.new()

#endregion


func _ready() -> void:
	movement.setup(self)


func _physics_process(delta: float) -> void:
	movement.update(delta)
	velocity = movement.movement_state.Speed


func _enter_tree() -> void:
	add_to_group(PLAYER_GROUP)


func get_death() -> PlayerDeath:
	return get_node_or_null("Death") as PlayerDeath


func get_ejection_bridge() -> PlayerColorEjectionBridge:
	return get_node_or_null("Color/PlayerColorEjectionBridge") as PlayerColorEjectionBridge


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		movement.dispose()


func _input(event: InputEvent) -> void:
	if movement.player_input != null and movement.movement_enabled:
		movement.player_input.capture_event(event)


@export_group("Ultra Assistance")
@export var UltraAssist: bool = true
@export_range(0.0, 0.2, 0.01) var UltraGroundGrace: float = 0.06
