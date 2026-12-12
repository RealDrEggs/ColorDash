Paint LavaIce.tscn as an 8x8 TileMapLayer. Grounded normal movement on these tiles has no horizontal acceleration, friction, or steering, including when crouched. Entering speed is retained until a collision or another movement action changes it. Jumping, air steering, and dash remain normal. At rest, walking cannot build speed on ice: jump, dash, or approach from normal ground.

Run Levels/LavaIceGym.tscn. Dark sections are normal ground; pale blue sections are ice. The test route has a long ice stretch and a normal-ground break to compare braking.

The surface follows the player color: BLUE is safe frictionless ice; RED (yellow/orange in-game) is lethal lava. Visuals switch between pale blue and orange. Lava kills on any side, including resting contact after a color switch. Standard ground stays unchanged.
