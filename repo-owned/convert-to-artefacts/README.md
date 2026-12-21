# Convert to Artefacts

A specification-driven skill for games, 3D assets and worlds, interfaces, animation and video. Start with the intended experience, resolve missing requirements, choose a stack, check the actual build host, and verify the result against the specification.

## Install

```sh
npx skills add rajivmehtaflex/power-utility --skill convert-to-artefacts
```

## Example prompts

- Use $convert-to-artefacts to plan a cinematic product film for a Linux VM. Ask me about the audience, shots and delivery format before choosing tools.
- Use $convert-to-artefacts to build a browser 3D product viewer from my GLB. Inspect the VM and project first, then install only the authorized missing dependencies and verify interaction.
- Use $convert-to-artefacts to design a polished macOS interface. Explain the build and target requirements and provide a specification only.

## Package guide

- `SKILL.md` contains the workflow and scope rules.
- `references/` covers intake, stack selection, Linux provisioning, game, 3D, UI, video, review and worked prompts.
- `assets/` contains specification and evidence templates.
- `scripts/preflight.sh` inventories the current host without installing anything. Pass relevant profiles such as `host blender three` or `cmd:git`.
- `scripts/smoke.sh` runs a small Blender, GLB or media proof in a writable scratch directory. It retains evidence files. Run only the checks relevant to the project.

A remote VM must be accessible to the agent for a real inventory. Browser rendering occurs on the browser's device. A Linux host cannot verify a native macOS build without access to a suitable Mac.
