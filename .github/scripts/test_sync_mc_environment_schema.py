"""Command line of sync_mc_environment_schema.py, run on a copy of the script in a minimal tree."""
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = ".github/scripts/sync_mc_environment_schema.py"
STALE = '{\n  "definitions": {\n    "mycarrierHelm": {}\n  }\n}\n'


class CommandLine(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = pathlib.Path(tmp.name)
        self.target = self.root / "charts/mc-environment/values.schema.json"
        for path in (self.target, self.root / "charts/mycarrier-helm/values.schema.json", self.root / SCRIPT):
            path.parent.mkdir(parents=True, exist_ok=True)
        self.target.write_text(STALE)
        (self.root / "charts/mycarrier-helm/values.schema.json").write_text('{"type": "object"}\n')
        shutil.copy(pathlib.Path(__file__).with_name(pathlib.Path(SCRIPT).name), self.root / SCRIPT)

    def run_script(self, *args):
        return subprocess.run([sys.executable, "-I", SCRIPT, *args], cwd=self.root, capture_output=True, text=True)

    def test_an_unknown_argument_fails_and_writes_nothing(self):
        for argument in ("--chek", "--chec", "check", "-h"):
            with self.subTest(argument=argument):
                self.assertNotEqual(self.run_script(argument).returncode, 0)
                self.assertEqual(self.target.read_text(), STALE)

    def test_the_stale_copy_message_names_a_command_that_runs_from_the_root(self):
        result = self.run_script("--check")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(f"run python3 {SCRIPT} and commit", result.stderr)
        self.assertEqual(self.run_script().returncode, 0)
        self.assertEqual(self.run_script("--check").returncode, 0)


if __name__ == "__main__":
    unittest.main()
