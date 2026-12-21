# Review, scale and release

## Compare like with like

Keep the same scene, seed, inputs, viewpoint, resolution and device for before-and-after comparisons. Record any difference in conditions.

- Capture starting state, change and result. For a longer clip, inspect a contact sheet of nine evenly spaced frames for composition, then watch at normal speed. Look for clipping, floating or sliding feet, camera jumps, texture flicker, stutter, text hidden by effects and audio drift. A recording may lack audio. Check the actual source.
- For interaction, repeat the awkward case and a second full run. For a static model, inspect views and reimport it. Match review to the requested output. For human perception such as legibility or comprehension, record who reviewed it. If human feedback is required, ask via the structured question tool with the sample and one specific question.
- Record each finding as requirement ID, exact state or timestamp, observation, proposed cause, minimal fix and retest. Separate observations from guesses. Resolve blockers and misleading behavior before motion, readability and decorative polish. Recheck the original behavior after each change.

Example: R2, narrow app window. Reset is clipped. Let the preview shrink, then reach Reset with the keyboard at minimum size. Attach the revised screenshot and actual result.

## Budget the next increment

Use measured samples. At 60 fps a frame has about 16.7 ms. For real-time work measure typical and slow frames, startup, memory, asset sizes and draw calls where relevant. For UI compare response and resize behavior. For film, sample easy and hard frames and estimate total time and disk use. At 8 seconds per frame, 450 frames take an hour before retries and encoding. Examples are illustrative.

For long or unattended work, clarify missing resource limits and permissible actions first. Isolate experiments, protect credentials and respect workspace permissions. Test one item, confirm failures are visible, then batch. Save checkpoints with completed IDs, sources, output paths and recovery steps. Stop at the agreed limit or a failed dependency. Preserve prior working output. Time limits alone cannot enforce spending limits. Report actual use when available, otherwise label estimates.

## Prove delivery

- **Game** — Launch the exported game outside its editor. For Godot on Mac verify matching export templates and the macOS preset. For the browser serve the built output in a fresh session and check for missing resources. Complete and restart the main loop.
- **3D** — Open the final asset in the intended importer or viewer. Check scale and dependencies away from the source directory. Supply the requested editable and exchange files.
- **UI** — Test a fresh copy of the intended build or review the requested prototype. Verify the main task and recovery at agreed sizes and input modes.
- **Video** — Check the delivered movie in a second player with sound, plus required captions and versions. Verify the final output rather than relying on an editor preview.

For local tests, label the build as local. For actual external Mac distribution distinguish Developer ID signing and notarization from App Store submission. Keep private credentials outside the project. Do not publish, upload or submit simply because packaging was requested.

A check passes only with a matching observed result on the current revision. Keep unavailable tests unverified or blocked, name the missing capability and give the exact remaining test. Include the agreed deliverables and credits. Record readiness per output for mixed projects.
