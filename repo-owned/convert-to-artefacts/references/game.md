# Game route

**Decision.** What can a player learn, do and repeat in a single short session? Put the goal, input, feedback, success or failure, and restart in the spec. Match the requested perspective and controls. Use an original setting and mechanics appropriate to the brief.

## Select the runtime

- For a standalone Mac game, Godot with GDScript is a starting option for scenes, input, physics, audio and menus. Reuse an existing engine such as Unity or Unreal when it fits. Test one scene on the target machine before an engine change.
- For a browser 3D game, consider Three.js with Vite and Playwright for browser checks. For 2D, choose a suitable 2D runtime or canvas and keep the asset workflow proportional.
- A browser test verifies a browser build. Use engine tests and native capture for native gameplay. Measure performance without recording as well if capture affects it.

## Build in dependency order

1. Block out the route or playfield. Set scale, input response, camera and collision. Check corners, walls, boundaries and recovery. Verify the action is possible with the specified device.
2. Add one goal and its feedback. Tie animation, sound, score and state change to the same event. Test a held key, rapid repeated input and leaving the interaction area.
3. Make pause, resume, failure and retry behave consistently where applicable. Reset position, timers, audio, prompts and progress together. Preserve intentional saved progress.
4. Apply one representative finished asset, material and lighting treatment. Check whether the objective survives bright and dark backgrounds. Add readable HUD elements and focus states, then expand the world.
5. Capture a complete attempt including restart. Check whether a first-time player can finish without hints. Repeat from the exported build. If further levels reuse a mechanic, test at least one boundary between them.

**Example acceptance test.** Starting from the pier, approach the switch from both directions. Holding the action key produces one click and one light event. Moving away clears the cue. Restart twice and verify the original dark state both times.

For large worlds, profile frame-time spikes, visible geometry, memory, loading and draw calls on a fixed route. Try simpler distant models, repeated meshes or shadow adjustments one at a time. Preserve comparison images and the user's visual priorities.
