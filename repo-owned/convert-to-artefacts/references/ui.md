# User interfaces and product motion

**Decision.** Name one person, one primary task and the state that proves completion. Clarify whether the deliverable is a design, a clickable demonstration or a working feature. Respect the existing design system, platform and authorized data sources.

## Layout before effects

1. Sketch the entry, primary action, feedback and recovery path. Give the user one obvious next move. Choose representative content including a long label, an empty list and a missing preview. Label mock data.
2. Connect the primary control and visible result to the same state. Confirm selection, editing, undo or reset behavior before animations. Define what survives relaunch if applicable.
3. Use a clear type scale, consistent spacing, aligned controls and purposeful contrast. Keep focus cues visible. Test hover, pressed, active, disabled, loading, error, success and empty states where applicable. Preserve legibility on both dark and light imagery.
4. Build for the actual surface. SwiftUI in Xcode suits a native Mac window. Add RealityKit if rotation or inspection helps the task. Use the existing web or mobile framework for those surfaces and engine-native controls for game UI. Figma, Inkscape or Krita can support layout, icons or painted elements. Avoid unnecessary dependencies.
5. Verify keyboard traversal, focus order, labels, contrast, resizing and reduced motion. On touch devices check reach, hit areas and gestures. For a static mockup, annotate intended behavior and identify untested interactions.

**Worked check.** A beacon inspector has a list, a preview and controls. With the keyboard alone, select a beacon, change brightness, then reset. The preview and label reflect the selected beacon. At minimum width, reset stays reachable. A missing preview explains how to recover without losing edits.

For product motion, extract reusable transitions for selection, cursor movement, text, reveal and reset. Give each a trigger, duration and end state. Preview each in context along with a reduced-motion alternative. In a film, check that motion leads the eye to the actual change and leaves time to read.
