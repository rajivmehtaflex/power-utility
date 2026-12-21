# Skill Collections — Cross-Agent Mono-Repo

Spec: https://agentskills.io/specification.md · 83 skills · updated 2026-11-08

[![skills.sh](https://skills.sh/b/rajivmehtaflex/power-utility)](https://skills.sh/rajivmehtaflex/power-utility)

Normalized copies of every user-added skill. Live sources
(~/.hermes/skills, ~/.agents/skills, ~/Documents/Dev/Skills) are never modified;
re-sync with `uv run python -m src.skill_collections.sync`.

## Install with `npx skills` (all agents)

The [skills CLI](https://github.com/vercel-labs/skills) auto-detects installed
agents (Claude Code, Codex, Cursor, Copilot, OpenCode, …) or takes `--agent`:

```bash
# Install ALL 83 skills (auto-detect agents, interactive pick)
npx skills add rajivmehtaflex/power-utility

# List available skills without installing
npx skills add rajivmehtaflex/power-utility --list

# Install ONE specific skill
npx skills add rajivmehtaflex/power-utility --skill get-info

# Install the 1-minute video generation skill
npx skills add rajivmehtaflex/power-utility --skill 1-minute-video-gen

# Install SEVERAL skills
npx skills add rajivmehtaflex/power-utility --skill modal-deploy --skill gh-cli-ops

# Install dynamic-orchestrator for Codex globally
npx skills add rajivmehtaflex/power-utility --skill dynamic-orchestrator --agent codex --global --copy -y

# Install ALL skills to a specific agent
npx skills add rajivmehtaflex/power-utility --all --agent claude-code

# Install globally (user-level) instead of project-level
npx skills add rajivmehtaflex/power-utility --skill get-info --global

# Non-interactive (CI-friendly): auto-confirm
npx skills add rajivmehtaflex/power-utility --skill get-info -y

# Install from a direct skill path in the repo
npx skills add https://github.com/rajivmehtaflex/power-utility/tree/main/profile/research/get-info

# Try a skill ONCE without installing (prints the prompt)
npx skills use rajivmehtaflex/power-utility --skill get-info

# Update installed skills to latest
npx skills update rajivmehtaflex/power-utility

# Remove an installed skill
npx skills remove get-info
```

## Use `dynamic-orchestrator`

Invoke the skill explicitly with a substantive implementation request:

```text
$dynamic-orchestrator

Add CSV export to the reporting module.

Goal: users can export the currently filtered report as a CSV file.
Acceptance criteria:
- preserve the active filters and column order;
- handle empty results with a valid header-only CSV;
- add focused tests for filtered and empty reports;
- run the relevant test suite and report the exact verification output.

First inspect the repository and decide whether delegation is useful. If you
delegate, keep file ownership disjoint, route all findings through the lead,
and use a separate reviewer before reporting completion. If the runtime has no
real subagent controls, state that limitation instead of simulating agents.
```

### Variant parameters at a glance

| Variant | Flag(s) | Example |
|---|---|---|
| Install everything | `--all` | `npx skills add rajivmehtaflex/power-utility --all` |
| Pick one skill | `--skill <name>` | `npx skills add rajivmehtaflex/power-utility --skill modal-deploy` |
| Pick many skills | repeat `--skill` | `--skill get-info --skill gh-cli-ops --skill xurl` |
| Wildcard all skills | `--skill '*'` | `npx skills add rajivmehtaflex/power-utility --skill '*'` |
| Target one agent | `-a/--agent <name>` | `--agent codex` (claude-code, cursor, copilot, opencode, …) |
| Target several agents | repeat `-a` | `-a claude-code -a codex` |
| All agents | `--agent '*'` | `npx skills add rajivmehtaflex/power-utility --agent '*' --skill get-info` |
| User-global install | `-g/--global` | installs to user skill dir, not the project |
| Copy instead of symlink | `--copy` | durable files for CI/containers |
| Yes to all prompts | `-y` | non-interactive installs |
| List only | `--list` | see the catalog before choosing |
| Use without install | `npx skills use <src>` | one-shot prompt to stdout |

### Other install paths

- **GitHub CLI** (v2.90+): `gh skill install rajivmehtaflex/power-utility get-info`
- **Manual**: copy a skill dir into your agent's skills folder (e.g. `~/.claude/skills/`, `~/.agents/skills/`, `~/.hermes/skills/<category>/`)
- **Any agentskills.io-compatible client** — spec: https://agentskills.io/specification.md

### Verify a skill (agentskills.io spec)

```bash
npx skills-ref validate <skill-dir>
```

### Repo-owned skills and generated refresh (maintainer)

`repo-owned/` contains skills maintained directly in this repository. The
`unsloth-workflows` skill covers Linux/NVIDIA Unsloth setup, datasets and Data Recipes,
SFT, LoRA/QLoRA/QAT, CPT, GRPO/GSPO reasoning, evaluation, export (Dynamic 3.0 GGUFs),
local API serving, and framework-wide guidance:

```bash
npx skills add rajivmehtaflex/power-utility --skill unsloth-workflows
python repo-owned/unsloth-workflows/scripts/unsloth_workflow.py doctor --project .
```

The `hf-generative-model-converter` skill converts pinned Hugging Face
generative models to GGUF (source-built llama.cpp toolchain with CPU and
CUDA GPU backends), ONNX (Optimum export plus a provenance-verified ONNX
Runtime), or LiteRT-LM bundles (Google AI Edge), validates the converted
model by real inference against frozen fixtures, and publishes verified
packages to the Hugging Face Hub behind a SHA-256 manifest and a guarded
publication helper.

Verified routes (linux-x86_64 CPU and CUDA GPU, every claim backed by recorded evidence):

| Route | Verified tuple(s) | Status |
|---|---|---|
| GGUF — text-generation (F16 master) | `Qwen/Qwen3-0.6B` | conversion-verified; numerical parity failed at the declared metric and is disclosed |
| GGUF — text-generation (CUDA F16) | `Qwen/Qwen3-0.6B` | conversion-verified; source build with CUDA/CUBLAS, full layer offload to CUDA0 (Tesla T4); parity failed (disclosed) |
| GGUF — text-generation (Q8_0) | `Qwen/Qwen3-0.6B` | conversion-verified; numerical parity **passed** at the declared metric (first fully-passing conversion) |
| GGUF — text-generation (Q4_K_M) | `Qwen/Qwen3-0.6B` | conversion-verified; parity failed (disclosed) — compact size, unverified fidelity |
| GGUF — vision-language | `HuggingFaceTB/SmolVLM-256M-Instruct` | conversion-verified; two-image protocol fully passed |
| ONNX — text-generation | `Qwen/Qwen3-0.6B` | conversion-verified; onnxruntime is a declared, provenance-verified official wheel (no silent prebuilt); parity disclosure recorded |
| ONNX — vision-language | — | **blocked** (probed 2026-09-28: `idefics3` absent from optimum-onnx 0.1.0's export mapping — latest release; re-openable by an upstream exporter PR) |
| LiteRT-LM — text-generation | `Qwen/Qwen3-0.6B` | conversion-verified; `.litertlm` bundle on declared, provenance-verified official wheels; parity disclosure recorded; requires disclosed conversion flags |
| LiteRT-LM — vision-language | — | not pursued (no assumed route in the plan) |

### Verification hardware requirements

CPU routes were verified on the project's recorded baseline host: **Linux x86_64, 4 CPU cores,
14 GB RAM, no GPU**. The CUDA route was verified on a host equipped with an **NVIDIA Tesla T4 GPU
(16 GB VRAM, CC 7.5)** running driver 610.57.04 and CUDA 12.6. Model scale verified so far is
0.6B-parameter (text) and 256M-parameter (vision) classes.

Accelerator backends status:

| Backend | Hardware | Software prerequisites | Status | Notes |
|---|---|---|---|---|
| llama.cpp CUDA | NVIDIA GPU (compute capability ≥ 6.1) | NVIDIA driver ≥ 535, CUDA toolkit 12.x | **verified** (2026-09-29) | Verified on Tesla T4 (16 GB, CC 7.5, driver 610.57.04, CUDA 12.6.85); full offload to CUDA0 |
| onnxruntime GPU | Same NVIDIA GPU as above (CUDA EP) | Driver ≥ 535, CUDA 12.x + cuDNN 9.x matching the `onnxruntime-gpu` wheel, declared-wheel provenance re-recorded | unverified | `CUDAExecutionProvider` becomes the recorded backend; CPU parity comparisons repeated |
| llama.cpp Metal | Apple Silicon (M1 or later), ≥ 8 GB unified memory (16 GB comfortable) | macOS with Xcode command-line tools (Metal is built into the llama.cpp build) | unverified | Also covers the macOS-host evidence gap recorded in every recipe's limitations |
| Vulkan (llama.cpp) | Any Vulkan 1.2+ GPU — covers AMD/Intel discrete and some integrated | Vulkan loader + SDK for the build | unverified | Cross-vendor option where CUDA is unavailable |
| LiteRT GPU / NPU | GPU with OpenCL/OpenGL or WebGPU support; NPU per vendor SDK (Intel / Qualcomm) | ai-edge-litert GPU accelerator (bundled) or vendor NPU SDK per its `npu-sdk` extra | unverified | The engine already registers GPU/WebGPU accelerators; verification is the missing part |

Disk/RAM guidance for repeat runs of the verified CPU routes: 14 GB RAM is sufficient; keep
~20 GB free disk per active round (fp32 exports reach ~3 GB per artifact plus staging copies;
locked envs are ~1–2 GB each).

The skill package is Apache-2.0 — converted models keep their own source
license terms, and publication requires that license status be resolved first:

```bash
npx skills add rajivmehtaflex/power-utility --skill hf-generative-model-converter
uv run --project tools/skill-validation skills-ref validate repo-owned/hf-generative-model-converter
```

The `hf-model-evaluator` skill inspects any Hugging Face model repository or
collection URL, probes the host system's hardware (CPU RAM, NVIDIA GPU VRAM, and
free disk), and evaluates whether the model can run locally. It maps models to
Colibri native execution engines (RAM-resident vs SSD expert streaming) and GGUF
runtimes, generating tailored `hf download` and execution commands.

```bash
npx skills add rajivmehtaflex/power-utility --skill hf-model-evaluator
python repo-owned/hf-model-evaluator/scripts/check_hf_model.py --check-env
```

The `convert-to-artefacts` skill guides games, 3D assets, interfaces, animation and video from a brief through specification, stack selection, Linux VM preflight, authorized dependency setup and verification. It covers headless Blender, Three.js and other tools when the requested outcome needs them.

```bash
npx skills add rajivmehtaflex/power-utility --skill convert-to-artefacts
```

After installation, invoke the skill in Codex with a brief describing the result
you want. For example

```text
$convert-to-artefacts

Build an interactive 3D product viewer for the browser using my product GLB.
The build host is a Linux VM. Ask me about any missing requirements, inspect
the available tools, and propose the smallest suitable stack. Ask before
installing missing dependencies. Verify that the model loads and can be rotated.
```

For a specification-only animation project, try

```text
$convert-to-artefacts

Plan a 15-second cinematic product animation. Help me define the shots and
delivery format, then recommend the tools and checks needed on my Linux VM.
Provide the specification only.
```

The `explainify` skill turns a topic, URL, pasted text, or UTF-8 `.md`/`.txt`
file into an accurate, audience-appropriate explanation in two v0.1 formats:
STE-inspired simplified English (approximate, not validated for ASD-STE100
conformity) or a short silent explainer video (1280×720, 30 fps, H.264, at most
60 seconds) rendered locally from an adaptable Python template via uv. Every
run resolves source provenance, builds a shared teaching brief, and gates
delivery on format-specific verification — meaning preservation for writing;
storyboard validation, stream/decode checks, and scene-frame inspection for
video:

```bash
npx skills add rajivmehtaflex/power-utility --skill explainify
```

The `get-remote-ui` skill provisions, attaches, and tears down a remote X11 GUI
session (Google Chrome, an Electron app, or any Linux GUI binary) on Modal,
RunPod, GitHub Codespaces, or Google Colab, streamed to macOS over **Xpra →
OpenSSH → Cloudflare Access/Tunnel** with an isolated `sshd` and split-mode
tunnel credentials:

```bash
npx skills add rajivmehtaflex/power-utility --skill get-remote-ui
uv run --project tools/skill-validation skills-ref validate repo-owned/get-remote-ui
```

Example prompts for `get-remote-ui`:

```text
Set up Chrome on my Modal session `modal-head` so I can browse localhost:7860 there.
```

```text
Give me a remote browser on Colab with microphone support.
```

```text
Tear down the Colab remote UI and tell me what's still running.
```

Generated collections must be built in a separate staging directory and then
imported. The import updates only `agents-shared/`, `dev-workspace/`, and
`profile/`; it preserves `repo-owned/`, `docs/`, and repository metadata:

```bash
python tools/import_generated_skills.py /path/to/staged-collection --repo .
```

### Prompt cookbook: `unsloth-workflows`

Use these prompts after installing the skill. Start each request by naming the
mode you want: **Discuss** is read-only, **Prepare** creates reviewable files,
and **Execute** may install packages and run GPU work inside the selected
project.

#### Build a mental model

```text
Use unsloth-workflows in Discuss mode. Explain how CPT, SFT, DPO, GRPO,
LoRA, QLoRA, full fine-tuning, quantization, GGUF, and vLLM fit together.
Use one small customer-support example and clearly separate the training
objective from the parameter-update method. Do not install anything.
```

#### Inspect a Linux/NVIDIA machine

```text
Use unsloth-workflows in Discuss mode. Inspect this Linux/NVIDIA project with
doctor only. Report the Python version, NVIDIA driver, visible GPU memory,
CUDA availability, expected project environment, and any blocker. Do not
create `.unsloth`, install packages, or download a model.
```

#### Prepare a dataset and configuration

```text
Use unsloth-workflows in Prepare mode. I have `data/support.jsonl` with
ChatML messages. Validate required roles, empty responses, duplicates,
train/eval overlap, and likely token-length risks. Create a reviewable
`run.json` for QLoRA SFT of `Qwen/Qwen2.5-0.5B-Instruct`, max sequence length
512, batch size 1, 10 smoke-test steps, and an explicit evaluation file.
Do not install packages or start training.
```

#### Run a small SFT job

```text
Use unsloth-workflows in Execute mode for this project. First run doctor,
then validate the configured train and eval files, then create or reuse the
project-local `.unsloth/venv`. Run a 10-step QLoRA SFT smoke test, save a
checkpoint, record model revision, dataset hashes, dependency versions, and
the chat template, and report each phase separately. Stop before training if
the host is not Linux with a visible NVIDIA GPU.
```

#### Compare the base model with the adapter

```text
Use unsloth-workflows in Execute mode. Evaluate the base model and the adapter
from `outputs/` on `data/eval.jsonl`. Support either ChatML or Alpaca records,
report held-out loss, exact-match when expected answers exist, and save sample
generations. Load only one model copy at a time if VRAM is limited. Do not
claim improvement unless the measured results support it.
```

#### Export and verify a model

```text
Use unsloth-workflows in Execute mode. Export the trained adapter from
`outputs/` as a merged 16-bit model and as GGUF Q4_K_M. Preserve tokenizer and
chat-template metadata. Reload every format that the selected runtime
supports, run a short generation, and report which artifacts were actually
verified. Keep the original training output unchanged.
```

#### Ask for an advanced workflow (GRPO / Reasoning)

```text
Use unsloth-workflows in Prepare mode. I want to train a vision model with
GRPO using a reward function that checks structured answers. Read the current
official Unsloth example, check the installed API and GPU requirements,
prepare a task-specific script and dependency list, and propose a bounded
smoke test. Do not execute until the script and risks are reviewable.
```

#### Serve locally or connect to a coding agent

```text
Use unsloth-workflows in Discuss mode. Explain how to run the trained model as a
local OpenAI/Anthropic-compatible HTTP API server, share it over LAN or a
Cloudflare tunnel, and connect it as the backend LLM for Claude Code or Hermes
Agent. Do not run any commands.
```

#### Diagnose a failed run

```text
Use unsloth-workflows in Discuss mode to diagnose this failure. Inspect the
command, resolved config, environment report, traceback, and output directory.
Classify the cause as data, chat-template/tokenization, dependency/CUDA,
memory, training configuration, or export/runtime mismatch. Give the smallest
safe next check and do not reinstall or delete anything.
```

For reliable results, include the model revision, dataset paths, intended
training method, GPU name and memory, sequence length, output directory, and
whether the request is a smoke test or a production run.

### Prompt cookbook: `hf-generative-model-converter`

Use these prompts after installing the skill to convert, validate, and package generative models across supported runtimes (GGUF, ONNX, LiteRT-LM):

#### Convert to GGUF with CUDA acceleration (NVIDIA Tesla T4 / CC ≥ 6.1)

```text
Convert Qwen/Qwen3-0.6B to GGUF for llama.cpp with CUDA GPU acceleration.
Build llama.cpp v0.5.0 with -DGGML_CUDA=ON, offload 28/28 layers to GPU (-ngl 99),
validate output against the frozen fixtures, and package the staged GGUF model with
a SHA-256 artifact manifest.
```

#### Convert to GGUF on CPU with quantization

```text
Convert Qwen/Qwen3-0.6B to GGUF F16 master on CPU and produce a Q8_0 quantized
variant using llama-quantize. Validate both variants against the frozen fixtures,
disclose measured token-set Jaccard parity, and run the offline staged reload test.
```

#### Export to ONNX Runtime (CPU)

```text
Export Qwen/Qwen3-0.6B to ONNX text-generation with past using optimum-cli.
Apply the declared head_dim cache-shape patch and verify inference outputs under
CPUExecutionProvider against the PyTorch reference.
```

#### Export to LiteRT-LM bundle (.litertlm) for Google AI Edge

```text
Convert Qwen/Qwen3-0.6B to a .litertlm dynamic-int8 bundle using litert-torch and
litert-lm-builder. Enforce the required --mask_as_input=True --transpose_kv_cache=True
flags for context length 2048, and verify prefill and decode with XNNPACK CPU engine.
```

#### Package and publish to Hugging Face Hub

```text
Package the verified conversion artifacts in the stage directory, build and verify
artifact-manifest.json against the Draft202012 schema, verify no secret tokens or
.cache residue are present, and publish to my private Hugging Face Hub repository
with streamed remote content verification.
```

### Prompt cookbook: `explainify`

Use these prompts after installing the skill
(`npx skills add rajivmehtaflex/power-utility --skill explainify`; add
`--global --copy` to install it for every project). Writing works with file
access only. Video additionally needs `uv`, `ffmpeg`/`ffprobe` with an H.264
encoder, and image inspection for full verification — run the skill's
`scripts/check_env.py --format explainer-video` preflight if unsure. Videos are
silent, at most 60 seconds, and land in a fresh
`explainify-output/<slug>-<timestamp>/` directory together with the render
script, storyboard, and verification notes.

#### Simplified-English explanation of a topic

```text
Explainify ring attention in simplified English for a reader who knows basic
transformer attention but nothing about distributed inference.
```

You get `<slug>-asd-ste100.md` — STE-inspired simplified English (explicitly
approximate, not ASD-STE100-validated), with source attribution and a stated
list of omissions.

#### Explainer video of one mechanism

```text
Make an explainer video of how UTF-8 encodes a character — short byte
sequences for common characters, longer ones for rare characters — ending on
why old ASCII text is already valid UTF-8.
```

You get a silent MP4 (1280×720, 30 fps, H.264) plus the reproducibility
bundle; re-render it anywhere with
`uv run <slug>-render.py --storyboard <slug>-storyboard.json --output <new>.mp4`.

#### Re-explain a URL or a local file

```text
Explainify https://www.joelonsoftware.com/2003/10/08/the-absolute-minimum-every-software-developer-absolutely-positively-must-know-about-unicode-and-character-sets-no-excuses/
as a 40-second video for a curious reader unfamiliar with encodings.
```

```text
Explainify ./notes/longitude-history.md in simplified English, and keep the
teaching brief as a second file.
```

URL runs record retrieval status and never silently fall back to model
knowledge; file runs preserve the source's dates, negations, and uncertainty
qualifiers.

### Prompt cookbook: `rust-to-python-bridge`

Use these prompts after installing the skill
(`npx skills add rajivmehtaflex/power-utility --skill rust-to-python-bridge`;
add `--global --copy` to install it for every project). Study, feasibility,
and environment preflight are strictly read-only — the skill always reports and
**pauses for your approval** before any file is edited, dependency installed,
or build run. Implementation requires the project's Rust toolchain (`cargo`)
and a Python interpreter; the workflow was verified end-to-end with a PyO3 +
Maturin bridge (Rust `sum_as_string` / `count_primes` callable from Python).

#### Assess whether Rust is worth it (read-only)

```text
Our Python image decoder is too slow for the batch job. Don't change anything
yet — assess whether a Rust bridge is worth it for this workload and show me
what you would propose.
```

You get a feasibility report (Feasible / Conditional / Not recommended), a
read-only environment preflight table with evidence, and a proposed Rust
responsibility plus Python-callable API — then the skill stops at the approval
gate instead of implementing.

#### Implement a new bridge after approving the proposal

```text
Expose the checksum code in rust/ to Python as verify_checksum(path) -> str.
```

#### Extend an existing bridge

```text
Add hash_file(path, algorithm) to our existing sample_bridge Rust extension
and keep the type stubs in sync.
```

Mid-implementation findings that change the approved API or scope send the
skill back to the approval gate; the completion report claims only measured
performance and states remaining limitations.

### Prompt cookbook: `hf-model-evaluator`

Use these prompts after installing the skill
(`npx skills add rajivmehtaflex/power-utility --skill hf-model-evaluator`;
add `--global --copy` to install it across all coding agents on the machine).
The tool uses Python's standard library and the official `hf` CLI for preflight
diagnostics, zero-download architecture and size extraction, hardware fit checking
(CPU RAM, NVIDIA GPU VRAM, free disk), and Colibri/GGUF runner selection.

#### 1. Assess a Hugging Face model against local hardware

```text
/hf-model-evaluator can my machine run https://huggingface.co/Qwen/Qwen2.5-Coder-32B-Instruct?
```

The agent runs the preflight diagnostic, inspects the repository's configuration and weights, compares RAM/VRAM/Disk thresholds, and returns an actionable verdict (`PASS`, `TIGHT`, or `NEEDS_RAM`/`NEEDS_DISK`) along with exact download and run commands.

#### 2. Evaluate a GGUF quantization repository

```text
/hf-model-evaluator check https://huggingface.co/mradermacher/Ornith-1.5-27B-A3B-CoderX-GGUF and pick the best quantization for my GPU
```

The agent lists all available quantizations (e.g. `Q4_K_M`, `IQ4_XS`, `Q8_0`), identifies which variants fit into your GPU VRAM vs CPU RAM, and generates tailored `hf download` and `coli import` commands.

#### 3. Batch evaluate an entire Hugging Face Collection

```text
/hf-model-evaluator evaluate collection https://huggingface.co/collections/LiquidAI/lfm3-6adc03dcfe62bfd2fcd8eea7
```

The agent resolves all models in the collection, evaluates each against available RAM, VRAM, and storage, and presents a comparison table showing which models fit your machine and how to run them.

#### 4. Automated agent planning with JSON output

```text
Inspect https://huggingface.co/puwaer/DeepSeek-V4-Flash-0731-reap-150b with hf-model-evaluator --json and create an execution plan for Colibri
```

The agent queries the model in `--json` mode to programmatically extract the MoE expert count, dense layer residency requirements, and expert streaming storage paths to prepare the serving environment.

### Plugin authoring for DeepSeek Harness: `zcode-dsh-plugin-creator`

Use these prompts after installing the skill
(`npx skills add rajivmehtaflex/power-utility --skill zcode-dsh-plugin-creator`).
It authors DeepSeek Harness (DSH) 0.2.x plugins end to end — slash commands,
model tools, skills, agent presets, and action cards — as installable dsh
bundle packages: an intake interview fills the gaps, the Cordis package is
scaffolded against the pinned release (`engines.dsh`, typed registration APIs),
then the plugin is built, installed into a throwaway `DSH_HOME` profile, and
verified with compose/schema baseline diffs plus a runtime probe overlay.
Model-turn checks need `DEEPSEEK_API_KEY`; service-level checks do not.

#### 1. Create a slash-command plugin (no model turn; renders in the chat UI)

"Create a dsh plugin named @local/standup that adds the /standup command;
it should print today's date and read a checklist path from config."

#### 2. Create a model-facing tool (called by the model during turns)

"Build a dsh tool plugin @local/wordcount exposing a word_count tool that
returns word and character counts for text the model passes in."

#### 3. Ship an agent skill through a plugin (model-invocable instructions)

"Author a dsh plugin @local/review-style that registers a review-style skill
with my PR review checklist; make it model-invocable only."

#### 4. Declare an agent preset (declarative, no code)

"Add a dsh preset bundle @local/preset-reviewer with a reviewer preset that
enables the todo tool and the feedback command over the standard agent."

#### 5. Add an interactive action card (model proposes, user acts)

"Create a dsh plugin @local/rename-card with a confirm-rename action card
(approve/dismiss verbs) and its gating skill; verify it in a web profile."

#### 6. Troubleshoot an installed plugin (inspect before proposing)

"The /greetz command from @local/my-greetings is not showing up in my dsh
web profile — diagnose why using the skill's verification ladder."

#### 7. Iterate and roll back safely

"Change the standup command's date format to ISO week, prove the change
reaches runtime in a throwaway profile, then update my dev profile — and if
anything fails, leave it unchanged and tell me how to recover."

### Prompt cookbook: `cloudflare-tunnel`

Install the skill with `npx skills`:

```bash
# Install into your detected coding agent(s)
npx skills add rajivmehtaflex/power-utility --skill cloudflare-tunnel

# Or install globally with copied files (CI/containers/all projects)
npx skills add rajivmehtaflex/power-utility --skill cloudflare-tunnel --global --copy -y
```

Prerequisites: `cloudflared` (authenticated with `cloudflared tunnel login` on the control host), `curl`, `jq`, and POSIX `sh` (optional `cf` CLI or `CLOUDFLARE_API_TOKEN` for DNS/route collision checks, and `dig`). All skill-managed tunnel state lives isolated under `~/.cloudflared/skill/<name>/` and never modifies `~/.cloudflared/config.yml`.

#### Expose a local HTTP app or dev server

```text
Use cloudflare-tunnel to expose http://127.0.0.1:8080 at myapp.example.com.
Run preflight and DNS collision checks first, confirm the plan with me before
creating anything, then start the tunnel and verify HTTP reachability.
```

#### Expose a static folder (with secret guard)

```text
Use cloudflare-tunnel to serve ./dist at preview.example.com. Verify no .env
or secret files are in the directory, confirm the plan, and verify it loads.
```

#### Check status, stop, or tear down cleanly

```text
Check the status of all skill-managed Cloudflare Tunnels, then tear down
skill-myapp cleanly (removing its DNS CNAME, tunnel, and local state).
```

### Re-sync from live sources (maintainer)


```bash
cd ~/Documents/Dev/pi-local-dev-exp-v1
uv run python -m src.skill_collections.sync            # full rebuild
uv run python -m src.skill_collections.sync --dry-run  # plan only
```

Live sources (~/.hermes/skills, ~/.agents/skills, ~/Documents/Dev/Skills)
are never modified — only these copies are normalized.

## Index

| Name | Group | Category | Spec-compliant | Description |
|---|---|---|---|---|
| `convert-to-artefacts` | repo-owned | creative | yes | Specify and verify games, 3D, UI, animation and video, with prompt-driven stack selection and Linux environment provisioning. |
| `explainify` | repo-owned | creative | yes | Turn a topic, URL, pasted text, or markdown file into STE-inspired simplified English or a verified silent explainer video. |
| `unsloth-workflows` | repo-owned | mlops | yes | Explain, prepare, and execute Unsloth workflows on Linux/NVIDIA machines. |
| `get-remote-ui` | repo-owned | devops | yes | Stream and manage remote Linux GUI sessions from macOS. |
| `hf-generative-model-converter` | repo-owned | mlops | yes | Convert pinned Hugging Face models to GGUF, ONNX, or LiteRT-LM, validate by real inference (CPU/CUDA), and publish verified packages with a SHA-256 manifest. |
| `hf-model-evaluator` | repo-owned | mlops | yes | Evaluate any Hugging Face model or collection against local hardware (RAM, VRAM, Disk) and Colibri/GGUF engines. |
| `rust-to-python-bridge` | repo-owned | software-development | yes | Assess feasibility, preflight the build environment read-only, then implement Python-callable Rust (FFI) bridges behind a user-approved scope. |
| `zcode-dsh-plugin-creator` | repo-owned | software-development | yes | Create, build, install, and verify DeepSeek Harness (DSH) plugins — slash commands, model tools, skills, agent presets, and action cards — with an intake interview and an isolated end-to-end verification ladder. |
| `cloudflare-tunnel` | agents-shared | — | yes | Expose local HTTP or TCP services, dev servers, or static directories to a custom domain over Cloudflare Tunnels with DNS collision checks, isolated per-tunnel configuration, lifecycle management (start, stop, status, teardown, garbage collection), persistent user services, split-mode remote host deployment, and Cloudflare Access verification. |
| `data-to-okf` | agents-shared | — | yes | Converts any local folder of mixed documents (docx, pdf, xlsx, duckdb, csv, imag |
| `release-notes` | agents-shared | — | yes | >- |
| `gemini-api-cli` | dev-workspace | — | yes | Drive the Google Gemini API from a shell: text, image, TTS, music, video, file/YouTube analysis, SRT transcripts, and background managed agents. |
| `graph-flow` | dev-workspace | — | yes | Use when coordinating a repository implementation from a goal through approved,  |
| `intent-first-action-boundaries` | profile | assistant-behavior | yes | Use for question-vs-action intent routing. |
| `hermes-agent-api-bridge` | profile | autonomous-ai-agents | yes | Bridge Hermes Agent to external apps via subprocess or HTTP. |
| `pi-operator` | profile | autonomous-ai-agents | yes | Operate and verify the Pi coding-agent CLI safely. |
| `subagent-orchestration` | profile | autonomous-ai-agents | yes | Decompose implementation plans into parallel-safe task waves and dispatch them v |
| `dynamic-orchestrator` | profile | autonomous-ai-agents | yes | Coordinate substantive implementation work with real subagents using adaptive assignments, lead-mediated handoffs, review, and verified reporting. |
| `html-artifact` | profile | creative | yes | Build self-contained HTML files to explain, plan, or review. |
| `interactive-3d-web` | profile | creative | yes | Build self-contained interactive 3D scenes with Three.js: orbit controls, transl |
| `procedural-3d-composite-scenes` | profile | creative | yes | Design, debug, verify, and parallelize Three.js scenes that combine organic char |
| `jupyter-live-kernel` | profile | data-science | yes | Iterative Python via live Jupyter kernel (hamelnb). |
| `knowledge-bundle` | profile | data-science | yes | Research knowledge bundles and query database schemas. |
| `cli-tool-installation` | profile | devops | yes | Install, verify, and expose command-line tools on the user's machine, including  |
| `colab-cli-authentication` | profile | devops | yes | Use for Colab CLI OAuth2/ADC authentication lifecycle. |
| `colab-operator` | profile | devops | yes | Operate Google Colab sessions via the `colab` CLI. |
| `colab-ssh-setup` | profile | devops | yes | \"Use when setting up Colab SSH for VSCode via colab CLI.\" |
| `hermes-home-maintenance` | profile | devops | yes | Audit and clean ~/.hermes safely by separating core state from caches, logs, and |
| `hermes-worker-provisioning` | profile | devops | yes | Use when provisioning Hermes worker profiles. |
| `hermes-workspace-management` | profile | devops | yes | Manage and clean up Hermes Desktop Project workspaces. |
| `kanban-orchestrator` | profile | devops | yes | Decomposition playbook + anti-temptation rules for an orchestrator profile routi |
| `kanban-profile-manager` | profile | devops | yes | Use when managing Kanban profile reuse or provisioning. |
| `kanban-worker` | profile | devops | yes | Pitfalls, examples, and edge cases for Hermes Kanban workers. The lifecycle itse |
| `modal-deploy` | profile | devops | yes | Deploy GPU-enabled applications to Modal with pre-check workflow, optimization p |
| `modal-deploy-ssh` | profile | devops | yes | Launch and tear down named Modal SSH sessions wired into VS Code Remote-SSH. |
| `python-version-management` | profile | devops | yes | Force Python versions via uv for cloud compatibility. |
| `system-update` | profile | devops | yes | Use when the user asks to update/upgrade system packages and CLI tools — Homebre |
| `web-service-launch` | profile | devops | yes | Launch a web service (e.g., Chainlit, FastAPI) on a specific port, handling port |
| `gh-cli-ops` | profile | github | yes | Use for any gh CLI or GitHub-via-terminal task; routes refs. |
| `github-codespace-ssh` | profile | github | yes | Manage and SSH into GitHub Codespaces via gh CLI. |
| `hermes-model-management` | profile | hermes | yes | Add, find, and use models in Hermes that are NOT in the interactive provider pic |
| `hermes-token-usage` | profile | hermes | yes | Query Hermes's token, cost, and model-usage telemetry. Two paths: SQLite state.d |
| `local-model-endpoints` | profile | hermes | yes | Hermes picker omits local Ollama models `ollama ls` shows. |
| `okf-visualization` | profile | knowledge-management | yes | Visualize an OKF knowledge bundle; use npx okapi-okf first. |
| `heartmula` | profile | media | yes | HeartMuLa: Suno-like song generation from lyrics + tags. |
| `1-minute-video-gen` | profile | media | yes | Generate duration-aware videos through OpenRouter with prompt review, resolution/audio controls, and frame-continuous segment assembly. |
| `browser-preview-ops` | profile | misc | yes | Use when opening or verifying any web page in Hermes. |
| `hermes-desktop-plugins` | profile | misc | yes | Write desktop app plugins that add UI panes and commands. |
| `hermes-themes` | profile | misc | yes | Author a Hermes color theme that skins every surface. |
| `svg-illustration` | profile | misc | yes | Create hand-coded SVG illustrations (characters, scenes, icons) as standalone .s |
| `yuanbao` | profile | misc | yes | Yuanbao (元宝) groups: @mention users, query info/members. |
| `audiocraft` | profile | mlops | yes | AudioCraft: MusicGen text-to-music, AudioGen text-to-sound. |
| `colab-llm-inference` | profile | mlops | yes | Use when running LLM inference on Colab GPUs. |
| `llm-agent-lifecycle` | profile | mlops | yes | Unsloth GRPO training, HF export and vLLM serving lifecycle. |
| `llm-cpu-calculator` | profile | mlops | yes | Estimate CPU and RAM needs for plain-English LLM workloads. |
| `pi-model-specialization-orchestration` | profile | mlops | yes | Use when orchestrating staged local-model specialization. |
| `remote-gpu-model-specialization` | profile | mlops | yes | Use for SSH GPU model specialization workflows. |
| `segment-anything` | profile | mlops | yes | SAM: zero-shot image segmentation via points, boxes, masks. |
| `workflow-contract-gap-analysis` | profile | mlops | yes | Use when comparing setup and downstream pipeline workflows. |
| `command-output-tables` | profile | productivity | yes | Render command output (e.g. ls -alr) as a lossless table. |
| `document-generation` | profile | productivity | yes | Generate and verify professionally formatted PDF, DOCX, and Excel documents from |
| `petdex` | profile | productivity | yes | Install and select animated petdex mascots for Hermes. |
| `tui-widgets` | profile | productivity | yes | Author live widget apps for the Hermes TUI dock. |
| `evaluation-prompt-design` | profile | research | yes | Design, categorize, refine, and publish structured test prompts for comparing AI |
| `get-info` | profile | research | yes | Use when the user asks for news, information, or research on any topic within a  |
| `hermes-web-research` | profile | research | yes | Exa MCP backstops research engines with no web backend. |
| `polymarket` | profile | research | yes | Query Polymarket: markets, prices, orderbooks, history. |
| `technical-source-comparison` | profile | research | yes | Research current technical announcements, APIs, runtimes, and provider behavior  |
| `agent-skills-discovery` | profile | software-development | yes | Discover and install Agent Skills via npx and gh skill. |
| `agent-skills-publishing` | profile | software-development | yes | Use when adapting or publishing a Hermes skill for the cross-agent Agent Skills  |
| `chrome-prompt-api-pitfalls` | profile | software-development | yes | Use for Chrome Prompt API, Pyodide WASM, or COEP apps. |
| `code-explainer` | profile | software-development | yes | Use when building interactive codebase explainers. |
| `codebase-exploration` | profile | software-development | yes | Explore codebases with CodeGraph: symbols, calls, impact. |
| `cross-agent-skills` | profile | software-development | yes | Use when adapting, publishing, or installing skills across multiple AI coding ag |
| `git-workspace-init` | profile | software-development | yes | Make a root git repo over nested repos; skip gitlink traps. |
| `hermes-desktop-session-telemetry` | profile | software-development | yes | Use for session telemetry widgets. Seed from session.info. |
| `pi-extension-authoring` | profile | software-development | yes | Use when authoring TypeScript Pi extensions. |
| `pi-extension-explorer` | profile | software-development | yes | Explore Pi ecosystem repos with CodeGraph and Mermaid. |
| `pi-orchestrated-remote-workflows` | profile | software-development | yes | Use for Pi extensions coordinating resumable remote phases. |
| `prepare-python-folder` | profile | software-development | yes | Sets up a new Python project directory using uv. |
| `project-feature-maintenance` | profile | software-development | yes | Study, plan, harden, and verify project/workspace features with scoped files, de |
| `prime-agent-docs` | profile | software-development | yes | Prime Agent docs: RLM subagents, daemon, SDK, ACP/RPC, extensions. |
| `pyscript-pyodide-worker` | profile | software-development | yes | Pyodide WASM apps in Web Workers. Use for Python-in-browser. |
