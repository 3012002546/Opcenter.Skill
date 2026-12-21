"""Offline tests with synthetic values and a disposable Git index."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from check_staged import inspect

HERE = Path(__file__).resolve().parent


class CheckStagedTests(unittest.TestCase):
    def test_sensitive_values(self):
        for value in (
            "-----BEGIN " + "OPENSSH PRIVATE KEY-----",
            "PuTTY-User-Key-File-" + "3: test",
            "ssh-ed25519 " + "A" * 40,
            "ghp_" + "a" * 36,
            "Bearer " + "z" * 20,
            "ssh " + "demo@test",
            "HostName " + "sample",
            "DESKTOP-" + "TEST123",
            "192." + "168.0.1",
            "fd12" + "::1",
            "C:" + "/Users/example",
            "\\" * 2 + "sample" + "\\share",
            "demo@" + "domain.invalid",
            "https://" + "a:b@" + "example.invalid",
            "$password" + " = 'test'",
            '"apiKey"' + ': "test"',
            "Server=sample;" + "Pwd" + "=test",
            '"targetHost"' + ': "sample"',
        ):
            with self.subTest(kind=value[:3]):
                self.assertTrue(list(inspect("sample.txt", value.encode())))

    def test_public_examples(self):
        for value in ("ssh $sshAlias", "password" + " = $env:VALUE",
                      "dev@users.noreply.github.com", '"machine": "OP-EXAMPLE"'):
            self.assertFalse(list(inspect("solution.example.json", value.encode())))

    def test_ignore_forced_add_and_partially_staged_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            def run(*args):
                return subprocess.run(args, cwd=tmp, capture_output=True)

            run("git", "init", "-q").check_returncode()
            (Path(tmp) / ".gitignore").write_bytes((HERE.parent / ".gitignore").read_bytes())
            for name in (".env", "id_ed25519", ".ssh/config", "solution.json", "release.json",
                         "project.local.json", "sample.key", "logs/sample.log", "result.zip"):
                run("git", "check-ignore", "-q", name).check_returncode()
                self.assertTrue(list(inspect(name, b"content")))
            sample = Path(tmp) / "sample notes.md"
            marker = "synthetic-only"
            sample.write_text("line one\n" + "password" + "=" + marker, encoding="utf-8")
            run("git", "add", sample.name).check_returncode()
            sample.write_text("safe", encoding="utf-8")
            check = (sys.executable, "-B", str(HERE / "check_staged.py"))
            result = run(*check)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(b":2: literal credential", result.stderr)
            self.assertNotIn(marker.encode(), result.stderr + result.stdout)
            run("git", "add", sample.name).check_returncode()
            run(*check).check_returncode()
            (Path(tmp) / "solution.json").write_text("{}", encoding="utf-8")
            run("git", "add", "-f", "solution.json").check_returncode()
            self.assertIn(b"private configuration", run(*check).stderr)


if __name__ == "__main__":
    unittest.main()
