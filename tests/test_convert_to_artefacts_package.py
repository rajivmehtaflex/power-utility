"""Portable package and preflight checks for convert-to-artefacts."""
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "repo-owned" / "convert-to-artefacts"


class ConvertToArtefactsTests(unittest.TestCase):
    def test_catalog_and_frontmatter(self):
        text = (SKILL / "SKILL.md").read_text()
        frontmatter = text.split("---\n", 2)[1]
        fields = dict(line.split(": ", 1) for line in frontmatter.splitlines() if ": " in line)
        self.assertEqual(fields["name"], SKILL.name)
        self.assertLessEqual(len(fields["description"]), 1024)
        entries = [s for s in json.loads((ROOT / "MANIFEST.json").read_text())["skills"]
                   if s["name"] == SKILL.name]
        self.assertEqual(len(entries), 1)
        self.assertEqual(entries[0]["dest"], "repo-owned/convert-to-artefacts")
        self.assertEqual(entries[0]["description"], fields["description"])
        self.assertIn("--skill convert-to-artefacts", (ROOT / "README.md").read_text())

    def test_packaged_resources_and_links(self):
        for name in ("agents/openai.yaml", "assets/SPEC.md", "assets/PLAN-AND-REPORT.md",
                     "scripts/preflight.sh", "scripts/smoke.sh", "references/intake.md",
                     "references/provisioning.md", "references/stack.md", "references/game.md",
                     "references/3d.md", "references/ui.md", "references/video.md",
                     "references/review.md", "references/examples.md"):
            self.assertGreater((SKILL / name).stat().st_size, 0)
        for target in re.findall(r"\]\(([^)]+)\)", (SKILL / "SKILL.md").read_text()):
            self.assertTrue((SKILL / target).is_file(), target)

    def test_shell_syntax_and_inventory(self):
        for script in ("preflight.sh", "smoke.sh"):
            subprocess.run(["sh", "-n", str(SKILL / "scripts" / script)], check=True)
        probe = str(SKILL / "scripts/preflight.sh")
        result = subprocess.run(["sh", probe, "host", "web"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("host\tos\t", result.stdout)
        self.assertIn("candidate\tnode\t", result.stdout)
        result = subprocess.run(["sh", probe, "cmd:missing-artefact-test-command"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("required\tmissing-artefact-test-command\tmissing", result.stdout)
        self.assertEqual(subprocess.run(["sh", probe, "cmd:bad/name"],
                                        capture_output=True).returncode, 2)

    def test_smoke_rejects_missing_tools(self):
        with tempfile.TemporaryDirectory() as directory:
            env = dict(os.environ, PATH=directory)
            result = subprocess.run(["/bin/sh", str(SKILL / "scripts/smoke.sh"), "media"],
                                    cwd=directory, env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 1)
            self.assertIn("Missing required executable", result.stderr)
            self.assertEqual(list(Path(directory).iterdir()), [])


if __name__ == "__main__":
    unittest.main()
