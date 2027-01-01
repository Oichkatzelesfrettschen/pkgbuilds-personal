"""Runs stay offline, and qwen-lab-fetch downloads what models.allow names and nothing else."""
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import model_gate

REPO = "org/Model-1.0"
HERE = Path(__file__).resolve().parent


class Gate(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.lab = Path(folder.name)
        patch = mock.patch.dict(os.environ, {"HF_HOME": str(self.lab / "hf"), "HF_HUB_CACHE": "", "HUGGINGFACE_HUB_CACHE": ""})
        patch.start()
        self.addCleanup(patch.stop)

    def allow(self, text):
        (self.lab / "models.allow").write_text(text)

    def fetch(self, *arguments):
        environment = {**os.environ, "QWEN_LAB_HOME": str(self.lab), "QWEN_LAB_LIB": str(HERE),
                       "PYTHONDONTWRITEBYTECODE": "1"}
        return subprocess.run([sys.executable, str(HERE / "qwen-lab-fetch"), *arguments],
                              env=environment, capture_output=True, text=True, check=False)

    def test_missing_or_empty_list_allows_none(self):
        for text in (None, "", "# none yet\n"):
            if text is not None:
                self.allow(text)
            with self.subTest(text=text), self.assertRaises(PermissionError):
                model_gate.require_allowed(REPO, self.lab)

    def test_list_allows_the_exact_name(self):
        self.allow(f"# mine\n{REPO}  # small\n")
        model_gate.require_allowed(REPO, self.lab)
        for other in (REPO + "-other", REPO.lower(), "other/Model-1.0"):
            with self.subTest(other=other), self.assertRaises(PermissionError):
                model_gate.require_allowed(other, self.lab)

    def test_malformed_list_is_refused(self):
        self.allow("https://huggingface.co/org/Model\n")
        with self.assertRaises(ValueError):
            model_gate.require_allowed(REPO, self.lab)

    def test_local_means_a_path_or_a_cached_snapshot(self):
        self.assertFalse(model_gate.is_local(REPO, {}, self.lab))
        self.assertFalse(model_gate.is_local("/absent/m.gguf", {}, self.lab))
        self.assertTrue(model_gate.is_local(str(self.lab), {}, self.lab))
        (self.lab / "m.gguf").touch()
        self.assertTrue(model_gate.is_local("m.gguf", {}, self.lab))
        (self.lab / "hf/hub/models--org--Model-1.0/snapshots/abc").mkdir(parents=True)
        self.assertTrue(model_gate.is_local(REPO, {}, self.lab))
        # A run reads the cache its profile names.
        self.assertFalse(model_gate.is_local(REPO, {"HF_HOME": str(self.lab / "other")}, self.lab))
        self.assertTrue(model_gate.is_local(REPO, {"HF_HUB_CACHE": str(self.lab / "hf/hub")}, self.lab))

    def test_what_the_switches_do_not_cover_is_named(self):
        self.assertEqual(model_gate.past_offline(["llama-server", "--model", "/m.gguf", "--draft", "2"], {"A": "1"}), [])
        for argv, env in ((["-dr", "x"], {}), (["--docker-repo=x"], {}), ([], {"LLAMA_ARG_DOCKER_REPO": "x"}),
                          (["--tokenizer", "s3://bucket/x"], {}), (['{"model": "GS://bucket/x"}'], {})):
            with self.subTest(argv=argv, env=env):
                self.assertEqual(len(model_gate.past_offline(argv, env)), 1)

    def test_fetch_refuses_and_allows(self):
        refused = self.fetch(REPO, "--dry-run")
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn("models.allow", refused.stderr)
        self.allow(REPO)
        allowed = self.fetch(REPO, "--dry-run", "--include", "*Q4.gguf")
        self.assertEqual(allowed.returncode, 0, allowed.stderr)
        self.assertTrue(allowed.stdout.endswith(f"hf download {REPO} --include *Q4.gguf\n"))


if __name__ == "__main__":
    unittest.main()
