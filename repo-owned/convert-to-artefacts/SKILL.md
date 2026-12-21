---
name: convert-to-artefacts
description: Turn an idea, brief, reference or existing design into a specified, prototyped and verified game, 3D asset or world, user interface, animation or video. Use for new visual projects or substantial visual features, including specification-only requests. Choose a stack from the brief, inspect Linux VM capabilities and install authorized dependencies for these projects. Ask for missing requirements before building. Skip routine file conversions and unrelated code maintenance.
---

# Convert to Artefacts

Use specification-driven development. First identify the experience and how someone will recognize success. Turn that into requirements and checks, then choose the tools. Carry those same checks through the prototype, production and handoff.

Honor the requested scope. A brief, prototype, finished asset and release build are different deliverables. For a full build, continue through delivery. For planning only, deliver the requested specification or plan without implementing. For diagnosis only, inspect and report without installing. For setup only, stop after the requested environment checks and authorized setup. Keep the user's platform, chosen tools and project conventions. The lighthouse examples, Mac tools and sample budgets are illustrative.

## 1. Resolve missing user input

Read the request, previous answers, supplied references and relevant project guidance. Inspect existing work before asking about things you can establish locally. Distinguish confirmed requirements, decisions explicitly delegated to you, technical facts you can check and unresolved user choices.

**Always ask the user about missing or conflicting user requirements through a structured question tool before committing to a dependent decision.** This applies again when later stages expose a gap.

- Use the host's available AskUserQuestionTools interface (such as `AskUserQuestion`). In Codex, check direct tools first for `functions.request_user_input_async`. It can be available even when the separate `message_user__request_user_input` tool is restricted to Plan mode. Check discoverable equivalents such as `request_user_input` if needed. Follow the active tool schema and mode. Only if no structured tool is callable, ask directly in chat and wait. Never simulate a tool call or user answer.
- Check the shared fields and the selected medium in [the intake guide](references/intake.md). Ask one to three short, related questions per round. Start with the decision that changes the rest. Offer choices with consequences and allow a custom answer. Ask for text or references where choices would constrain the answer.
- An asynchronous dispatch, elapsed time, a highlighted default or an incomplete response leaves that question open. Stay on independent inspection or draft work only. If nothing independent remains, yield for the reply. Do not start implementation, generate production assets, install tools or export against an unresolved brief.
- Record answers, preserve earlier choices and ask only about remaining gaps. An explicit “you decide” delegates the indicated choices. State your selected values and rationale in the spec. Never make silence count as delegation. Skip redundant questions when all needed input is known.
- Ask for a choice when the requested result conflicts with feasibility. Offer a concrete tradeoff and preserve the original target until the user resolves it.

## 2. Write the specification before implementation

Use [the specification template](assets/SPEC.md) in the project's existing spec location or as a scoped project document. For a short or read-only request, put the same essentials in the conversation. Adapt templates in the target project, never in the installed skill.

1. Name the audience, action or change, intended result and exact deliverables. Describe the before, action and result in three beats.
2. Capture story or purpose, feel, look, limits and checks. Separate the smallest complete experience from later ideas. Define what is out of scope.
3. Assign stable requirement IDs. Give each mandatory outcome a reproducible test with an observable expected result. Include negative cases, measurable budgets and a review method for subjective qualities. Decide which evidence requires a human.
4. Show the working spec to the user before the build. Keep unresolved decisions visibly open. If approval was requested, obtain it through the question tool. When the user already authorized the work and all requirements are resolved, proceed without another confirmation.

## 3. Choose a stack from the brief

Use [the stack decision guide](references/stack.md) and read the relevant route below before finalizing the stack. Derive each stage and required utility from the output, audience, quality target, inputs and acceptance checks. Ask about the experience in plain language. Never require the user to know the tool names. Select only what the deliverable needs. Check the project and local capabilities, prefer a working stack, and explain each proposed addition. For multiple outputs, share the brief and source assets, then assign separate checks and packaging to each output.

- [Game](references/game.md) for native, browser, 2D or 3D play.
- [3D](references/3d.md) for standalone models, architectural reconstructions, worlds and reusable art within other routes.
- [UI](references/ui.md) for web, mobile, desktop, game interfaces and interactive previews.
- [Video](references/video.md) for rendered films, edited footage, animation and motion graphics.

Decide whether the project needs headless Blender for asset creation or offline rendering, Three.js for interactive browser 3D, both through a tested GLB handoff, or neither. Explain which parts run on the build host and which run on the viewer’s device. Preserve the chosen output when adapting to available hardware.

## 4. Check the environment and provision the selected tools

Follow [the provisioning workflow](references/provisioning.md) before a build or setup and whenever the execution target or requirements change.

1. Identify the actual build, render and test hosts. Treat the initial stack as provisional until the host checks confirm feasibility. On a Linux VM run [the read-only inventory](scripts/preflight.sh) inside the VM from the project environment. On other platforms use the applicable probes or native equivalents. Never treat a local result as evidence about an unconnected VM.
2. Map each requirement to the commands, libraries, fonts, codecs, drivers, SDKs and test tools actually needed. Check versions and effective capabilities. Distinguish missing, incompatible, inaccessible and optional items. Include project-specific shell utilities beyond the bundled profiles.
3. Compare the provisional stack with the findings. Prefer an available alternative that still satisfies the spec. Show the smallest installation plan. Reuse compatible tools. Resolve missing input and any required permissions with the structured question tool in step 1. Once authorized for setup, install the missing dependencies in the correct environment and record changes. Do not silently change quality or platform.
4. Recheck the environment and run a functional test for every required path before relying on it. Use [the smoke tests](scripts/smoke.sh) where applicable and the browser, engine or target checks in the provisioning workflow. Mark untested capabilities explicitly. Stop dependent work on failed checks.

## 5. Plan and prove the smallest version

Use [the plan and evidence record](assets/PLAN-AND-REPORT.md) to map each requirement to a milestone, test and output. Keep existing project files intact. Check versions and prerequisites, run one minimal example, then repeat it from the written steps. Keep sources, generated exports and evidence distinguishable. Record durable setup and test commands in the project's normal documentation.

Prototype the riskiest moment first with placeholders, a blockout, a rough interaction or a timed edit. Test the sequence without coaching. If it is unclear, change one variable and replay it before polishing. A technical smoke test cannot establish a viewer's reaction. If a required human judgment is missing, ask with the evidence attached or linked.

## 6. Produce, inspect and refine

Finish one representative asset, screen, shot or playable sequence before scaling. Check it at the actual size, viewpoint and target environment. Preserve the editable source. Track references, credits and licenses. Apply [review and release checks](references/review.md) to every route.

Test the most consequential failure first, save comparable evidence, fix it, and rerun the same check plus related regressions. Review the exported result separately. For a changed requirement, update the spec and affected tests first, preserve unrelated decisions, then resume at the earliest affected step. Reopen any results made stale by the change.

## 7. Deliver against the spec

Reconcile each requirement with actual evidence. Mark it passed, failed, blocked or unverified. Report partial results honestly. Include the requested artefacts, how to open or reproduce them, measured results, unresolved issues and decisions delegated to you. Keep a local build local unless distribution was authorized. If a check is blocked, complete independent work and say exactly what remains.

For worked examples, consult [the lighthouse walkthrough and ten reusable prompts](references/examples.md). Use them when teaching the process or adapting a brief, never as default project requirements.
