# Questions that shape the specification

Use the conversation as the first source. Keep a short list of known, delegated, discoverable and missing decisions. Ask the user for every missing user choice relevant to the requested stage. Treat version numbers, existing files and test results as facts to inspect. Leave unrelated fields out.

## Work from the largest decision down

1. **Outcome.** Who will use or watch this? What should they accomplish, understand or feel? What counts as finished for this request (concept, specification, prototype, source project, exported file or a combination)?
2. **Destination.** Where must it work? Identify device, platform, interaction method, viewing environment, format and any required technology. Distinguish a local deliverable from public distribution.
3. **Creative intent.** What one moment matters most? Ask about visual direction, tone, reference roles, required content and what to avoid. Determine which assets the user will supply, what can be generated and what may be reused.
4. **Limits and proof.** Identify hard deadlines, performance, cost, size, accessibility, privacy and delivery requirements that affect this project. Establish how the user will judge the first version. Ask whether unclear constraints are fixed, flexible or delegated. Offer a concrete test when users find metrics hard to choose.

For remote projects, distinguish where Codex can run commands from where the final artefact must work. Inspect OS and tools on the authorized host rather than asking the user to inventory packages. Clarify ambiguous quality in terms of appearance, responsiveness, resolution and delivery time. For example, ask whether a visitor needs to rotate the object, watch a polished film or do both. If terminal access or installation scope is unresolved, ask for the missing decision before changes. Do not assume every VM has a desktop, hardware rendering or administrative privileges.

Do not ask all four groups in advance. An answer about the destination can remove entire branches. When several directions are equally possible, ask which to deliver first and which are additional outputs. Ask about new tradeoffs as they arise.

## Medium-specific decisions

| Route | Clarify when missing | Example first question |
| --- | --- | --- |
| Game | Player goal, loop and failure/retry, perspective, controls, player count, device, first level and performance | Should a round end when the beacon lights, when time runs out, or another way? |
| 3D | Object or place, real or invented, dimensions and accuracy, style, camera distance, intended renderer, animation, editable source and exchange format | Will this be viewed up close, used in a real-time scene, or delivered as a printable model? |
| UI | Primary user task, surface, required screens and states, real or sample data, design system, devices, accessibility and handoff fidelity | Do you want a static layout, an interactive prototype with sample data, or a working feature connected to your system? |
| Video | Audience, message, length, orientation, frame rate where material, visual treatment, footage, narration, music, captions and final file | Where will this play, and what duration and framing does that destination need? |

## Example interaction

Request: “Turn this harbor idea into something cinematic.” The word cinematic describes a look. It does not choose the medium. In the question tool, ask what the audience should do. Offer watching a short film, exploring a playable harbor, or examining a 3D scene. Allow a custom response.

If the user picks a short film for a vertical display and supplies their logo, retain those facts. Ask about duration, use of sound and the closing message if missing. Skip game controls. If they delegate pacing and color, record the specific choices you make. If they answer only duration, keep the other open items pending.

If a later request changes delivery from vertical to landscape, revise the aspect requirement, shot framing, safe text area and export tests. Preserve settled choices such as the soundtrack. Do not report the previous portrait review as evidence for the new export.
