# Verify: preflight, compose, schema, runtime probe, lifecycle

Never claim a DSH plugin works from static reading alone. Run this ladder —
every step uses a throwaway profile under a temp `DSH_HOME`, so real user
profiles stay untouched. The earlier recipe was exercised on DSH 0.2.2-rc.1;
for 0.2.2-rc.5 qualify each check independently. Related:
`./bundle-anatomy.md`, `../SKILL.md`.

## 1. Preflight

```sh
dsh --version        # must equal the plugin's exact engines.dsh
node --version       # >= 24.9.0 (the release's own engine floor)
pnpm --version
ls ~/.dsh/profiles/  # or $DSH_HOME/profiles — which profiles exist
```

Also confirm the output directory is empty/absent and `lib/` was built.

## 2. Isolated profile, baseline, then install

Run these steps in a dedicated disposable shell; never overwrite an existing
`DSH_HOME`. Record process IDs you start and terminate only those processes.
Create the baseline after profile setup and any required host services, but
before installing the plugin under test. For action cards, enable the two
host services described below before the baseline. Treat schema command
failures as evidence to inspect, not as an automatic pass or an instruction
to ignore all failures.

```sh
VERIFY_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dsh-verify.XXXXXXXX")" || exit 1
readonly VERIFY_DIR
export VERIFY_DIR
trap 'test -n "${VERIFY_DIR:-}" && test -d "$VERIFY_DIR" && rm -rf -- "$VERIFY_DIR"' EXIT
export DSH_HOME="$VERIFY_DIR/home"
mkdir -p "$DSH_HOME"
dsh --profile verify --from-default-profile web --dump-config
# Capture BEFORE adding the plugin under test; inspect stderr and exit status.
if dsh --profile verify --dump-config-schema > "$VERIFY_DIR/schema-without.json" 2> "$VERIFY_DIR/schema-without.err"; then
  schema_without_status=0
else
  schema_without_status=$?
fi
dsh plugin --profile verify add file:/abs/path/to/your-plugin
```

- `--from-default-profile web --dump-config` creates the profile and prints
  its composition without serving the web app. Inspect output and confirm the
  profile exists. Fresh bundles historically:
  `["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-web-app"]`; `cordis.yml` is
  an empty list (`[]`).
- `dsh plugin add file:` forwards verbatim to pnpm in the profile directory;
  pnpm store and peer-dependency warnings are harmless here. Re-adding the
  same package name replaces the dependency without duplicating the entry.
- On 0.2.2-rc.1, `dsh plugin add` ALSO appends the package name to
  `dsh.profile.bundles` in the profile's `package.json` (at the end, after
  `@deepseek-ai/dsh-base`); verify by cat-ing that file, and add the name
  yourself (AFTER `@deepseek-ai/dsh-base`) if the entry is missing.

## 3. Compose check, then schema check (baseline diff)

```sh
dsh --profile verify --dump-config | grep -A4 <row-id>   # expect your row under "# == <package>"
```

Compare with the baseline captured above, from the same host-service setup:

```sh
if dsh --profile verify --dump-config-schema > "$VERIFY_DIR/schema-with.json" 2> "$VERIFY_DIR/schema-with.err"; then
  schema_with_status=0
else
  schema_with_status=$?
fi
diff <(sort "$VERIFY_DIR/schema-without.err") <(sort "$VERIFY_DIR/schema-with.err")
```

- The schema dump is a large JSON Schema on stdout; ALL diagnostics go to
  stderr; the command exits 1 whenever any error exists — even pre-existing.
  Inspect both saved exit statuses and verify that both JSON files contain
  valid schema output; a failed or missing dump cannot pass by equal stderr.
- Your row must appear in the schema's `x-cordis.entries` array with
  `"status": "schema"` and a `configRef` to its config definition.
- Compare actual diagnostics rather than assuming the old release's baseline.
  Investigate every new or changed diagnostic; do not mark the check as passed
  merely because the command ran. Action-card host-service diagnostics belong
  in the pre-plugin baseline, not in the plugin's post-install delta.

## 4. Runtime probe overlay

The only reliable runtime check: boot with an extra `--patch` overlay that
inserts a probe plugin. Keep the probe OUTSIDE the plugin package (temp
dir) — it ships to no one. Relative `name` in probe.patch.yml anchors BESIDE
the patch file:

```yaml
- insert:
    - id: probe
      name: ./probe.mjs
```

probe.mjs — the complete working template:

```js
import fs from "node:fs";
import path from "node:path";
const resultPath = path.join(process.env.VERIFY_DIR, "probe-result.json");
const trace = (m) => fs.appendFileSync(path.join(process.env.VERIFY_DIR, "probe-trace.log"), m + "\n");
const probe = (ctx) => {
  (async () => {
    try {
      const out = {};
      // ADAPT THIS BLOCK PER PLUGIN TYPE — see the table below.
      let def;
      for (let i = 0; i < 100 && !def; i++) {
        def = ctx.commands.find(undefined, "hello");
        if (!def) await new Promise((resolve) => setTimeout(resolve, 100));
      }
      out.registered = ctx.commands.list(undefined).some((c) => c.name === "hello");
      if (!def || !out.registered) throw new Error("command not registered");
      out.handlerResult = await def.handler({ rawInput: "Probe" });
      if (out.handlerResult.kind !== "success" || out.handlerResult.text !== "Hello, DSH, Probe!")
        throw new Error("unexpected handler result");
      fs.writeFileSync(resultPath, JSON.stringify(out, null, 2));
      process.exit(0);
    } catch (err) {
      trace("probe failed: " + err);
      fs.writeFileSync(resultPath, JSON.stringify({ error: String(err) }, null, 2));
      process.exit(3);
    }
  })();
};
probe.inject = ["commands"];
export default probe;
```

Boot and read the result:

```sh
rm -f "$VERIFY_DIR/probe-result.json"
if timeout 40 dsh --profile verify --patch "$VERIFY_DIR/probe.patch.yml" --port 0 --no-open; then
  probe_status=0
else
  probe_status=$?
fi
printf 'probe exit status: %s\n' "$probe_status"
test -f "$VERIFY_DIR/probe-result.json" && cat "$VERIFY_DIR/probe-result.json"
```

The OS-selected port avoids colliding with another web instance. Local socket
binding may require permission in a sandbox. This invokes the handler directly,
not command dispatch through a live agent;
report dispatch separately as unqualified unless exercised. Adapt the expected
text to the fixture's actual configuration. The probe polls for the specific
registration and fails on a bounded wait; `timeout` is the process backstop.
Require exit status zero and a newly written passing result; inspect both and end the probe process after
each run. Do not treat a fixed delay as proof that the host is ready.

## 5. Per-type runtime checks

| Type | Registry introspection | Direct execution |
|---|---|---|
| command | `ctx.commands.list(undefined)`, `find(undefined, name)` | `await def.handler({ rawInput: "..." })` |
| tool | `ctx.tools.definitions(undefined)`, `get(name, undefined)`, `schemas(undefined)` | `await ctx.tools.execute({ calls: [{ id: "probe-1", type: "tool-call", name, arguments: JSON.stringify({...args}) }], signal: AbortSignal.timeout(10000) })` — `arguments` is the raw JSON string; block type is `"tool-call"` (hyphen). Settled `results[0]` is `{callId, result:{isError, content, value}}` |
| skill | `await ctx.skills.list({})`; load with `await ctx.skills.get(name)`; subscribe `skills/change` for refresh | headless turn: `dsh --profile verify headless "use skill X"` (needs credentials — see honest reporting) |
| preset | `await ctx.agentPresets.list()` (stock profile: `standard`, `ptc`, `minimal`, `cordis`; plus `ctx.agentPresets.defaultId`) and `await ctx.agentPresets.resolve(id)` | selecting a preset for a session is a UI/agent action — assert presence and error-free resolve |
| action card | the web template ships NO `action-cards` rows — first enable the service (see below), then prove kind registration via the duplicate-register throw and the gating skill via `ctx.skills.list()` | `ctx.actionCards.act(agent, callId, verb, payload)` / `record(agent, decision)` need a live agent with a logged card — see honest reporting |

Verified notes: `list(undefined)` reads the GLOBAL view (correct for
globally registering plugins). The global tools view at boot is SMALL (stock
web: only `working_directory`; many built-ins register per-agent), but a
third-party global tool DOES appear in `definitions(undefined)`. Inject only
what the probe touches, so boot fails loudly if a service is missing.

Action-card service enablement (proven on 0.2.2-rc.1): the stock web template
mounts neither half of the action-cards stack. Install both as plain deps and
wire their rows through the profile's own patch layer:

```sh
dsh plugin --profile verify add @deepseek-ai/dsh-action-cards@<pinned>
dsh plugin --profile verify add @deepseek-ai/dsh-client-ui-action-cards@<pinned>
# both print "declares no dsh.bundle — installed as a plain dependency" — expected
```

Then REPLACE the profile's `cordis.patch.yml` content (it starts as a bare
`[]`; appending after it is a YAML second-document error — rewrite the file):

```yaml
- insert:
    - id: action-cards
      name: '@deepseek-ai/dsh-action-cards'
    - id: client-ui-action-cards
      name: '@deepseek-ai/dsh-client-ui-action-cards'
```

Capture the baseline only after these host services are installed and enabled.
Do not label newly introduced diagnostics benign without evidence.

## 6. Lifecycle exercises

(a) Rebuild + reinstall with a VISIBLE behavior change:

```sh
pnpm build                                            # after editing src (changed output string)
dsh plugin --profile verify add file:/abs/path/to/your-plugin   # re-add picks up the rebuild
```

Then re-run the probe: the new string must appear in probe-result.json.
`file:` installs may be content-frozen into the profile's pnpm store. On the
same filesystem pnpm may HARD-LINK package files, so an in-place `tsc` rebuild
may propagate without re-add (observed) — do NOT rely on it: when pnpm warns
it cannot hard-link from its store, the copy is frozen and only re-add
updates it. Always re-add, then re-probe.

Config-source trap (verified): a behavior knob pinned by your patch row's
`config:` OVERRIDES the schema default at composition. Editing only the
source default and rebuilding changes nothing at runtime — change the row's
`config` in `cordis.patch.yml` too (or drop the override), re-add, re-probe.
A "visible change" exercise that stays invisible almost always hit this.

(b) Failed install — feed a broken package (invalid `package.json`, or
missing `files`/build output). Verified: pnpm fails with a clear parse error,
dsh prints `plugin command failed; diagnostics: <profile>/.plugin-manager/logs/operation-*/pnpm.log`,
and the profile's `package.json` (deps and bundles) is unchanged.

(c) Removal:

```sh
dsh plugin --profile verify remove @your-scope/your-plugin
dsh --profile verify --dump-config | grep -c <row-id>   # expect 0
```

Verified on 0.2.2-rc.1: `remove` drops the dependency AND the
`dsh.profile.bundles` entry; confirm both, and the row's absence above.

## 7. Cleanup

Stop only processes started by this verification, wait for them to exit, and
remove the unique `VERIFY_DIR` created above. Verify the variable is nonempty
and identifies that directory before removing it. Exit the disposable shell
to restore the caller's environment. Do this on success and failure alike;
never kill unrelated DSH instances or remove a pre-existing directory.

## 8. Honest reporting

A runtime check that was not exercised leaves the recipe UNQUALIFIED. Report
exactly which checks ran (compose, schema-diff, probe, lifecycle) and which
did not. Typical unverified leftovers: headless model turns — the headless
route requires `DEEPSEEK_API_KEY` (exported or in the credentials store);
web-profile account credentials do NOT satisfy it, so model-path checks
(tool invoked by the model, preset selection in a session, a card proposed
through `propose_action`) stay unqualified without that key —
`skills/change` timing, and action-card `act`/`record` (need a live agent
and a logged card; service-level proofs are the duplicate-register throw for
the kind and `ctx.skills.list()` for the gating skill).
Say so; never mark a plugin "verified" on static evidence.
