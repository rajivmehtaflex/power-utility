# Validation Report

Generated: 2026-09-17 00:00 UTC

WARN profile/profile/devops/modal-deploy: warning: SKILL.md has 1225 lines (>500 recommended)
WARN profile/profile/mlops/models/audiocraft: warning: SKILL.md has 566 lines (>500 recommended)
WARN profile/profile/mlops/models/segment-anything: warning: SKILL.md has 504 lines (>500 recommended)

Total: 81 skills; 81 spec-compliant; 0 failed

Repo-owned `unsloth-workflows`: spec-compliant; CPU tests pass. Linux/NVIDIA
end-to-end smoke evidence remains pending until a Linux/NVIDIA host is run.

---

## 2026-09-27 addendum — hf-generative-model-converter

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator re-run 2026-09-27;
warnings above predate this addendum and are preserved unchanged).

Repo-owned `hf-generative-model-converter`: spec-compliant; helper tests 29/29 and root
package/catalog tests pass. Real-conversion evidence (GGUF, `Qwen/Qwen3-0.6B` @ `c1899de`, llama.cpp
`v0.5.0`, Linux x86_64 CPU): source build, pinned conversion, functional smoke, staged reload, and a
real private Hub publication with remote content verification (10/10 files hashed) all **passed**;
numerical parity **failed** at the declared Jaccard-0.5 metric on 2/3 short fixtures (the near-limit
fixture matched the reference exactly) and is disclosed on the published model card. Scope: the single
verified recipe plus package/helper/catalog checks; VLM, ONNX, and LiteRT-LM rows remain
pending/unclaimed. Evidence: `docs/superpowers/verification/hf-converter/`.

## 2026-09-28 addendum — hf-generative-model-converter (ONNX round)

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator re-run 2026-09-28).

Repo-owned `hf-generative-model-converter` v0.3.0: spec-compliant; helper tests 30/30 and root
package/catalog tests pass. New verified row: ONNX text-generation (`Qwen/Qwen3-0.6B` @ `c1899de`,
optimum-onnx 0.1.0 / optimum 2.1.0, onnxruntime 1.30.0 declared official wheel with
provenance verified byte-for-byte, Linux x86_64 CPU): locked env, pinned export, functional smoke,
staged reload, and a real private Hub publication with remote content verification (14/14 files
hashed) all **passed**; numerical parity FAILED at the declared Jaccard-0.5 threshold
(0.300/0.171/1.000) and is disclosed on the model card and recipe — not relaxed. VLM ONNX is
deferred (2026-09-28 scope decision); LiteRT-LM remains planned. Recipe evidence:
`assets/recipes.json` (`onnx-qwen3-0.6b-linux-x64-cpu`); run record:
`docs/superpowers/verification/hf-converter/runtime-results-onnx.json`.

## 2026-09-28 addendum — hf-generative-model-converter (LiteRT-LM round)

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator re-run 2026-09-28).

Repo-owned `hf-generative-model-converter` v0.4.0: spec-compliant; helper tests 30/30 and root
package/catalog tests pass. New verified row: LiteRT-LM text-generation (`Qwen/Qwen3-0.6B` @
`c1899de`, litert-torch 0.9.4 + litert-lm-builder 0.17.1 + litert-lm/ai-edge-litert 0.17.1/2.2.0,
all declared official wheels with recorded provenance and a clean runtime-download audit, Linux
x86_64 CPU): locked env, export + `.litertlm` pack, functional smoke, staged reload, and a real
private Hub publication with remote content verification (4/4 files hashed) all **passed**;
numerical parity FAILED at the declared Jaccard-0.5 threshold on 1/3 fixtures (0.300/0.586/0.545,
near-limit fixture passed) and is disclosed — not relaxed. Disclosed upstream gap: the qwen example
requires `--mask_as_input=True --transpose_kv_cache=True` for engine compatibility. All three
targets (GGUF, ONNX, LiteRT-LM) are now conversion-verified for text-generation; VLM rows remain
deferred/not-pursued. Recipe evidence: `assets/recipes.json`
(`litertlm-qwen3-0.6b-linux-x64-cpu`); run record:
`docs/superpowers/verification/hf-converter/runtime-results-litertlm.json`.

## 2026-09-28 addendum — hf-generative-model-converter (quantized GGUF variants)

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator re-run 2026-09-28).

Repo-owned `hf-generative-model-converter` v0.5.0: spec-compliant; helper tests 31/31 (new
`.cache` residue guard) and root package/catalog tests pass. Two new verified rows: GGUF Q8_0
(parity **passed** at the declared Jaccard-0.5 threshold — 0.714/0.833/1.000 — first fully-passing
conversion) and GGUF Q4_K_M (parity **failed**, disclosed) — both functional smoke, staged reload,
and real private publications with remote content verification (10/10 files each). Disclosed:
llama.cpp CPU run-to-run output variance (threading) with the staged-reload gate switched to a
Jaccard criterion; `.cache` residue guard added to the manifest helper after a caught-and-fixed
polluted upload. Recipe evidence: `assets/recipes.json` (`gguf-qwen3-0.6b-q8-0-linux-x64-cpu`,
`gguf-qwen3-0.6b-q4-k-m-linux-x64-cpu`); run record:
`docs/superpowers/verification/hf-converter/runtime-results-quantized.json`.

## 2026-09-29 addendum — hf-generative-model-converter (llama.cpp CUDA accelerator)

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator re-run 2026-09-29).

Repo-owned `hf-generative-model-converter` v0.6.0: spec-compliant; helper tests 31/31 and root package/catalog tests pass. New verified row: llama.cpp CUDA accelerator text-generation (`Qwen/Qwen3-0.6B` @ `c1899de`, llama.cpp `v0.5.0` @ `7fe450e` built with CUDA 12.6 / CUBLAS for sm_75, NVIDIA Tesla T4 GPU 16 GB, Linux x86_64): source build (key `63a9b1871f60ea05`), conversion to F16 GGUF (1.5 GB), functional smoke with full GPU offload to CUDA0 (28/28 layers), staged reload (Jaccard 1.0), and signed artifact manifest all **passed**; numerical parity FAILED at the declared Jaccard-0.5 threshold on 2/3 short fixtures (0.263/0.125/1.000 — near-limit fixture exact match) and is disclosed on the model card and recipe — not relaxed. Hub publication recorded as pending (no HF_TOKEN provided in runtime environment). First verified accelerator route in the catalog. Recipe evidence: `assets/recipes.json` (`gguf-qwen3-0.6b-linux-x64-cuda`); run record: `docs/superpowers/verification/hf-converter/runtime-results-accel-cuda.json`.

## 2026-10-02 addendum — explainify (STE-inspired writing + silent explainer video)

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator re-run 2026-10-02; renderer contract tests 24/24 via uv --no-project runtime; pinned skills-ref f130f34, skills 1.7.0).

Repo-owned `explainify` v0.1.0: spec-compliant. Package ships `SKILL.md` (single-line description and compatibility), the `scripts/check_env.py` preflight and adaptable `scripts/render_video.py` template, `references/asd-ste100.md` and `references/video-style.md`, `assets/storyboard.schema.json`, `tests/test_video_contract.py`, a package README, and an MIT LICENSE. Validation performed: `skills-ref validate` PASS; renderer contract tests 24/24 via the separate `uv --no-project` runtime (shared validator lock untouched); two-topic render and teaching verification recorded under `docs/superpowers/verification/explainify/`. Catalog category `creative`; MIT at package scope (README and LICENSE present) — a deliberate deviation from the Apache-2.0 siblings, disclosed here. Evidence: `docs/superpowers/verification/explainify/`.

## 2026-10-17 addendum — modal-deploy-ssh

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator run 2026-10-17 on `modal-deploy-ssh`; earlier skills retain their 2026-10-02 validation status).

Profile skill `modal-deploy-ssh` v0.1.0: spec-compliant; `npx skills-ref validate profile/devops/modal-deploy-ssh` PASS. `SKILL.md` is 198 lines with a 644-character description and 206-character compatibility field; the name matches its directory. Ships `scripts/session_app.py` (env-parameterized Modal app: sshd on port 22, raw-TCP relay, key-only auth), `scripts/modal_ssh_session.py` (stdlib-only launch/stop/status with a managed `~/.ssh/config` block), a README, and `references/TROUBLESHOOTING.md`. End-to-end verified on Modal CLI 1.2.6 on 2026-10-17: launch → config upsert → SSH login → respawn rewrite (single block, new endpoint) → stop by app ID → block removal. Apache-2.0 declared at skill scope via the `license` field (name-only; no bundled LICENSE file). Catalog category `devops`.

## 2026-11-02 addendum — hf-model-evaluator (Hugging Face Model & Collection Hardware Evaluator)

Total: 81 skills; 81 spec-compliant; 0 failed.

Repo-owned `hf-model-evaluator` v1.0.0: spec-compliant; unit tests 6/6 pass via `python3 -m unittest`. Package ships `SKILL.md` (metadata author rajivmehtaflex, Apache-2.0 license, single-line description), `scripts/check_hf_model.py` (zero-dependency preflight and hardware evaluator for CPU RAM, GPU VRAM, and disk space with Colibri and GGUF runtime mapping and hf CLI v2.4+ integration), and unit tests under `tests/test_check_hf_model.py`. Catalog category `mlops`; spec-compliant.

## 2026-11-03 addendum — modal-deploy-ssh (persistent SSH function & uvx wrapper)

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator re-run 2026-11-03 on `modal-deploy-ssh`).

Profile skill `modal-deploy-ssh` v0.2.0: spec-compliant; `npx skills-ref validate profile/devops/modal-deploy-ssh` PASS. Switched from detached Modal sandbox to persistent Modal function (`modal.forward(port=22, unencrypted=True)`). Added `MIN_MODAL_VERSION = (1, 6, 3)` check and automatic `uvx --python 3.14 --from modal modal` fallback wrapper. Remote image pre-installs `gcc` in the base setup layer for `python:3.12-slim-bookworm` to ensure `aiohttp` builds succeed cleanly. Ships updated `scripts/modal_ssh_session.py`, `scripts/session_app.py`, `SKILL.md`, and `references/TROUBLESHOOTING.md`. Catalog category `devops`.


## 2026-11-08 addendum — zcode-dsh-plugin-creator (DSH plugin authoring)

Total: 81 skills; 81 spec-compliant; 0 failed (official `skills-ref` validator
run 2026-11-08 on `repo-owned/zcode-dsh-plugin-creator`).

Repo-owned `zcode-dsh-plugin-creator` v0.1.0: spec-compliant. Package ships
`SKILL.md` (single-line description, MIT, author rajivmehtaflex) and seven
reference recipes: five plugin types (command, tool, skill, preset, action
card), bundle anatomy, and a verification ladder. Qualification evidence
against DSH 0.2.2-rc.1 / Node 24.22.2 / pnpm 12.16.1: five deterministic
fixture packages built with zero TypeScript errors; each installed into a
fresh temporary `DSH_HOME` web profile via `dsh plugin add file:`; compose
rows and config verified in `--dump-config`; `--dump-config-schema` stderr
diffs show zero new diagnostics for command/tool/skill fixtures and same-class
additions only for preset (`unrecognized Loader tree carrier`, the baseline
class) and action-card rows (`Config is not a native Schemastery schema` — the
official zod-config row); runtime probes qualified command registry + handler
dispatch, tool structured execution through the tools service, skill registry
listing + load, preset roster + resolve, and action-card kind registration +
gating-skill presence; lifecycle exercises (rebuild with a visible behavior
change, failed install leaving the profile unchanged, clean removal) passed.
Model-turn checks (tool invoked by the model, preset selection in a session,
card proposed via `propose_action`) are unqualified in this environment: the
headless route requires `DEEPSEEK_API_KEY`, which account-based credentials do
not satisfy. Empirical gotchas discovered during qualification are documented
in the skill: `dsh plugin add/remove` manage the `dsh.profile.bundles` entry
automatically; a patch-row `config:` override masks source-default changes;
the action-cards stack ships outside the web template and needs both packages
plus profile patch rows.

## 2026-11-21 addendum — DSH rc.5 creator update

`zcode-dsh-plugin-creator` v0.2.0 targets DSH 0.2.2-rc.5. The command and
model-tool examples were built, installed, and probed in a disposable web
profile: both had schema rows and unchanged diagnostics against a captured
baseline; direct command-handler and structured tool-service results matched
expected values. Rebuild/reinstall changed those results as expected; a broken
package failed without altering the profile; removal cleared bundle entries,
dependencies, and rows. The schema baseline contained four carrier errors and
four warnings on this machine; it is not a portable expected count.

A separate disposable fixture registered and loaded a skill, resolved a preset,
and registered an action-card kind (including duplicate rejection). Reinstall,
failed-install handling, and removal were exercised. The preset introduced a
new carrier diagnostic, and the skill/action fixture did not provide a schema
row; the action-card fixture also used an installed-tree zod path. Therefore
preset and action-card schema and distribution packaging are not qualified by
that probe. Live-agent command dispatch, model-driven tool and skill calls,
preset selection, and action-card proposal and action were not exercised.
No persistent DSH profiles or credentials were used.

The static skill and action-card TypeScript examples compiled in an isolated
strict NodeNext project against the installed rc.5 declarations when the
plugin used the action-card package's zod 4.6.6. With a different top-level
zod 4.6.7, the action-card example instead produced TS2589; this is a type
check, not an action-card distribution or live-agent qualification. An
ephemeral read-only Codex session read the copied skill and its verification
reference from a disposable project skill directory; no persistent skill was
installed by this check.

The updated command probe in `references/verify.md` was also run as written:
it returned the expected handler result with the bundle installed and failed
within its bounded polling period after removal. Both runs used an OS-selected
port and suppressed browser launch.

Inspection of the installed rc.5 schema collector shows that its carrier
walker accepts the native Cordis group/include implementations and reports
other entry-group carriers as unrecognized. This explains the class of preset
schema diagnostic; it does not establish that every such diagnostic is safe,
or does it make the preset schema check pass.

A second disposable fixture separately changed a preset and an action-card
kind, rebuilt and reinstalled after each change, and observed the updated
preset roster/document and kind registration. Both fixture rows had schema
status and removal cleared both rows and the dependency. This fixture used
absolute paths to installed zod and Schemastery plus TypeScript suppressions;
it does not qualify portable packaging or strict type fidelity. Preset
carrier diagnostics still require investigation for each generated plugin.

## Addendum — convert-to-artefacts

Repo-owned package added with prompt-driven stack selection and Linux preflight, authorized provisioning and functional smoke checks. Catalog total is 83 skills. The existing get-remote-ui package was also added to the catalog after official validation. The official validator and four focused package tests passed for convert-to-artefacts.

Total: 83 skills; 83 spec-compliant; 0 failed (catalog status, with prior validation retained for existing entries).
