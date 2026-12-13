# Water

Run res://Levels/_Archive/WaterGym.tscn to try the pool, surface jumping, swimming and water dashes.

To place a pool:
1. Drag res://Environment/Water/Water.tscn into the individual level.
2. Position its root at the water's TOP LEFT, where the surface starts.
3. Set Size on that root in the Inspector (for example 160 x 64). Snap to your 8px grid if desired. Avoid rotating the pool: its surface and gravity are horizontal.
4. Paint the pool's solid walls/floor with your terrain tiles. The water itself is not solid. Do not paint a duplicate WaterSurface line over the pool; the water object includes its own animated line.

Movement follows Celeste's published Player.cs SwimBegin/SwimUpdate and water surface handling: directional swimming, 80 surface / 60 submerged horizontal speed, 600 acceleration, 400 speed reduction, 0.5 entry fall speed, -60 near-surface rise, normalized input, surface jumps, ledge escape, stamina and dash refills, and 0.75 dash speed. Existing jump, dash, collision and grab helpers handle the actual movement. Probe distances scale with the player's collider. Swimming is a separate SWIM state, visible in the Numpad 9 overlay. Swim values are in the Player Inspector under Swim. Ordinary water remains safe in both player colors.

Appearance controls on Water: Refraction Strength (submerged wavy distortion), Reflection Strength, Reflection Depth, Wave Strength, and Water Color. Above-surface scenery reflects vertically; submerged scenery and the character are refracted. The aquatic surface pixels are reused, switching blue/orange with the player. Entering/exiting and surface movement produce small ripple impulses. Camera transforms update during paused room pans while wave animation stays frozen.

Reflections read the currently rendered screen, so they show visible scenery rather than off-screen parts of a room. The BackBufferCopy belongs before the water body and captures the player/terrain before the water overlay. Keep the water at its default Z Index 20, above the player's 10. The water effect is a 2D reflection/refraction treatment inspired by Animal Well, not its original shader.

Reference: https://github.com/NoelFB/Celeste/blob/master/Source/Player/Player.cs (Swim State and post-movement surface handling).
