# Scenes to build levels

Drag these scenes from Godot's FileSystem into your level. TileMap layers start empty: select the layer and paint in the TileMap panel.

| Piece | Scene |
|---|---|
| Player (your authored settings) | `res://Player.tscn` |
| Automatic spawn / checkpoint | `res://Player/Respawn/Spawn.tscn` |
| Room camera bounds with size preset buttons | `res://Camera/RoomBounds.tscn` |
| Room exit / transition trigger | `res://Levels/RoomTransition/RoomExit.tscn` |
| Chapter room container | `res://Levels/RoomTransition/Rooms.tscn` |
| Plain solid terrain | `res://Environment/Tiles/SolidTerrain.tscn` |
| Smart snow, grass, dirt, wood or stone terrain | `res://Environment/Tiles/SnowTerrain/SnowTerrain.tscn` |
| Plants / icicle decoration | `res://Environment/Tiles/SnowTerrain/SnowDecoration.tscn` |
| Temporary crumble platforms | `res://Environment/Tiles/TemporaryPlatforms/TemporaryPlatforms.tscn` |
| Yellow color blocks | `res://Color/PaintedBlocks/YellowBlocks.tscn` |
| Blue color blocks | `res://Color/PaintedBlocks/BlueBlocks.tscn` |
| Neutral spikes | `res://Environment/Tiles/Spikes/NormalSpikes.tscn` |
| Yellow spikes | `res://Environment/Tiles/Spikes/YellowSpikes.tscn` |
| Blue spikes | `res://Environment/Tiles/Spikes/BlueSpikes.tscn` |
| Strawberry | `res://Collectibles/Strawberry/Strawberry.tscn` |

For native smart terrain, select **TileMap > Terrains**, choose **Snow**, **Grass**, **Dirt**, **Wood** or **Stone**, and paint with **Connect**. Each brush stays its own material. Color blocks, spikes, and crumble platforms use their own TileMap brushes.

Spikes have **Smart Orientation** enabled by default. Paint any spike brush beside solid terrain or color blocks; the spikes automatically face away from their mounting surface in the editor and at scene startup. Matching color blocks take priority. Floating spikes retain their painted direction, and equally supported corners retain their current facing. Turn Smart Orientation off on a spike layer for manual directions.

Place Spawn at the player's feet. Its default spawn ID is `default`; a player is created only when none exists. Drag `Camera/RoomBounds.tscn` into a level and select its CameraBounds root. Under **Size Presets**, click **Standard (320x180)**, **Tall (320x360)**, **Wide (480x180)**, or **Wide and Tall (480x360)**. The top-left corner stays in place, each instance keeps its own shape, and larger axes use Follow while single-screen axes use Locked. Preset dimensions are saved on each instance. Camera Movement can still be changed independently; edit Room Size and Room Origin for custom bounds, or disable Use Preset Layout to resize the child shape manually. Camera bounds do not kill the player.

For a chapter, instance Rooms under a Node2D chapter root and put your level instances directly under Rooms. The first child level supplies the initial spawn. Keep Spawn, RoomBounds, RoomExit and terrain inside each individual level. Set each RoomExit's Destination Room Name to the destination level's name under Rooms, and Destination Spawn Id to its entry marker. Resize the exit collision shape for the doorway. Camera and ColorSystem already autoload; do not instance extra copies.

Your authored chapters, standalone levels, and existing gameplay systems are retained. The old demo gyms, regression-test scenes, mock rooms, and one-off builders were removed from the game project.

Chapter 1 levels keep terrain, color blocks, spikes and crumble platforms under Environment. Navigation/Spawns contains Start (default), FromLeft (from_left), FromRight (from_right) and preserved authored checkpoints. Navigation/Exits contains ToPrevious and ToNext, linked by the actual Rooms child names in CHAPTER1.tscn. Entry markers use explicit safe heights because room elevations differ. The existing RoomManager supplies the freeze, smooth pan, checkpoint handoff and velocity preservation. The chapter scene owns order and placement only; edit doors and spawns inside the individual levels.

CHAPTER1 owns a Finish node. Its trigger uses the authored Area2D child and its collision shape. Move or resize Finish/Area2D in the main chapter scene to place the finish line; the script does not reposition it. Completion is accepted only while the final Rooms child is active. Reaching it displays chapter completion with Best time, Current time and Total Deaths. Timing starts on the first player-controlled movement, jump or dash and uses elapsed real time, including hitstop and room pans; death/respawn does not reset the run. Replay reloads the chapter and resets current stats. Best completed times are stored in user://chapter_records.cfg, separately for each chapter room order, so adding or reordering levels starts a new record comparison.

The project starts directly in Chapter 1 with one Play prompt over the level. During play, hold R for one real-time second to restart the current scene; early release cancels, and R must be released before restarting again. Restart clears the current run timer, deaths and strawberry progress while preserving saved best times. Best times are saved, but individual recent-run history is not recorded.

To adjust transitions, open the individual level and expand Navigation/Exits/ToNext or ToPrevious. Editable Children is enabled, so select CollisionShape2D to move or resize the actual trigger. Shapes are local to each instance. The exit root offers Fit doorway to entry (8x48) and Snap to room edge (keep size); these run only when clicked and do not overwrite later child edits. Navigation/Spawns/FromLeft and FromRight also expose their CollisionShape2D children, and their roots have Snap marker to 8px grid. Entry-marker roots are the player's feet position. Keep entry roots inside the room, clear of solids, and outside its exit trigger. Only the active room can trigger a transition, including when moving against a boundary with zero horizontal velocity.
