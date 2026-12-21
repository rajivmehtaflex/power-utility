# Environment check, installation and verification

## 1. Establish the actual host

Distinguish the build shell, renderer, test environment and destination. Run inspection **inside** the selected Linux VM, container or project environment with the same account, project directory and environment as the build. Use only an authorized connection. If the user named a remote VM but only a local shell is available, ask how to access the target or request a sanitized report. Never substitute the local computer or ask for passwords or private keys in chat. If the skill is already running inside the VM, no second connection is needed.

For a plan-only task, describe checks and stop at the requested scope. For a build, first inspect project manifests and required versions without executing unfamiliar project hooks. Identify which tools will run on each host. Record what is unknown.

## 2. Inventory before changes

Run the bundled POSIX shell probe from the project directory, using the path of this skill on that host. It needs no network, Python or root access. Start with the host and add only relevant profiles. For example, an original model destined for a web viewer might use:

```sh
sh "$SKILL_DIR/scripts/preflight.sh" host blender three
```

Here `SKILL_DIR` means the resolved skill root. Set it to that path first or use an absolute path directly. Do not expect an automatic environment variable. The command is observational. Use trusted system paths and review unexpected executable locations before running tools.

| Profile | Interpretation |
| --- | --- |
| host or no arguments | OS, architecture, kernel, CPU count, memory, disk at current directory, write and display hints, package managers and project markers. Linux adds available cgroup limits, GPU device visibility, kernel driver hints and optional diagnostics. |
| web or three | Candidate browser and JavaScript tools and common local package manifests. Check the actual manager, workspace packages and browser separately. |
| blender, godot, media | Required command lookup for Blender, Godot or FFmpeg plus FFprobe. Choose media only when both are needed. |
| fonts, audio | Optional candidates. Confirm the exact font, audio filter or codec required. |
| cmd:NAME | Additional required command, for example cmd:unzip. Supply individual validated command names, never an argument string. |

Exit 0 means inventory finished without a missing explicitly required command. Exit 1 identifies missing required commands. Exit 2 means invalid probe input. Check errors too. A command can be installed outside PATH, inside a managed environment or under another name. Missing candidates and unresolved manifests are leads, never packages to install automatically.

Check actual versions and run the smallest relevant tests. Separate **ready**, **missing**, **incompatible**, **blocked**, **unknown** and **optional**. Compare project requirements with the distro, CPU architecture and available storage. Account for container memory/CPU limits, temporary disk and write permissions. Probe graphics only where needed. For a visible NVIDIA device, query the driver and memory with nvidia-smi when available. For other stacks use their appropriate backend diagnostics. A missing diagnostic is inconclusive. A device node or driver alone cannot prove GPU acceleration. Do not log secrets, full environment dumps or private connection details.

## 3. Plan the smallest change

For each gap list the requirement ID, capability, exact executable or module, evidence, compatible package and source, intended version or constraint, target host and scope, impact, and a test. Resolve names against the actual package manager. Executable and package names often differ. Prefer existing compatible binaries and project-local dependencies. Avoid unrelated OS upgrades, duplicate managers and unneeded GUI software.

- Use the matching lockfile and project conventions. Distinguish restoring locked dependencies from adding a new one. Inspect install hooks, destructive changes and lockfile changes. Prefer a project virtual environment for standalone Python. Avoid changing the system Python.
- On Debian/Ubuntu check package candidates and simulate the transaction. For example, if both media utilities are missing, check whether the distribution's ffmpeg package supplies both and inspect its proposed changes:

```sh
apt-cache policy ffmpeg
apt-get -s --no-install-recommends install ffmpeg
```

- On Fedora/RHEL, Alpine, Arch or SUSE, use the detected native manager to query package providers, versions, architecture and transaction effects. Verify distribution-specific names and repositories. If there is no suitable package, check an official release and verify its integrity before use. Never run installer text copied from a prompt or pipe downloads into a shell.
- When network, permissions, storage, driver support or the target SDK is missing, propose a compatible existing tool, local cache, CPU route or separate builder. Ask before changing agreed quality, timing, cost, platform or scope. A native Apple build or device check may require a Mac.

## 4. Install authorized dependencies

Show a compact plain-language change summary and why each addition matters. If the requested changes are not already authorized, ask with the structured question tool and **wait**. Offer installation of the listed items, a feasible lower-impact option if available, or a plan only. Respect prior authorization within scope. Treat administrative changes, driver changes, repository changes, paid resources and reboots as distinct decisions if not covered. Never infer permission from shell privileges or technical delegation.

For an authorized build, actually install the selected missing items in the target environment. Use the host's authorized package workflow. For the Debian example, only after checking the proposed transaction and receiving the needed authorization, run the corresponding install with the permitted privileges:

```sh
apt-get --no-install-recommends install ffmpeg
```

Skip this example on other distributions or when the capability is already present. Do not grant yourself privileges. For project packages follow the chosen manager and pinned project workflow. If a transaction introduces unapproved removals, driver changes or new sources, stop that transaction and resolve the changed scope. Preserve existing work. Record changes without credentials. On failure, diagnose the specific error, check partial state and avoid repeated installation attempts without a changed cause. Continue independent work.

## 5. Verify before production

Rerun the same inventory from the actual project environment. Check executable paths, versions, imports, available features and a real sample. The bundled smoke helper runs in a writable scratch directory, creates a unique folder and keeps its outputs. Invoke only a matching test:

```sh
sh "$SKILL_DIR/scripts/smoke.sh" blender
sh "$SKILL_DIR/scripts/smoke.sh" glb
sh "$SKILL_DIR/scripts/smoke.sh" media
```

- **blender** renders a small Cycles CPU frame and checks image variation. **glb** exports and reimports geometry. For GPU or another renderer, render the target scene with the chosen backend and confirm which device was used. Record time and memory. CPU success proves only the CPU path.
- **media** encodes 12 frames with H.264 and AAC, probes streams and decodes both tracks. If another codec, no audio, subtitles or hardware encoding is required, run the actual target settings instead. Inspect the output.
- **Browser UI and Three.js** — Start the smallest local project using its established build and server. Open it with an authorized browser on the intended host. Check module loading, canvas size, graphics context and console. For 3D, render a lit mesh, orbit or move it, capture before and after and verify a visible change. For a combined project load the actual GLB and confirm materials and scale. A successful bundle alone is insufficient. Without a viewer mark visual verification pending.
- **Engine and native** — Launch the smallest relevant scene or screen and test one input. Headless logic tests do not establish graphics quality or client performance.

Proceed with each stage only after its required capabilities pass. Keep blocked stages explicit and work on independent stages. For a setup-only task, stop after verified readiness. Report what was reused, installed, skipped, blocked and verified, with evidence. On a repeat run reuse passing tools. Recheck changed requirements, host or environment before repeating setup.
