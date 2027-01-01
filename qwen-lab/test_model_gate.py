"""The download gate refuses what models.allow does not name."""
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import model_gate

REPO = "org/Model-1.0"


class Gate(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.lab = Path(folder.name)
        patch = mock.patch.dict(os.environ, {"HF_HOME": str(self.lab / "hf"), "HF_HUB_CACHE": ""})
        patch.start()
        self.addCleanup(patch.stop)

    def allow(self, text):
        (self.lab / "models.allow").write_text(text)

    def test_missing_list_allows_no_download(self):
        with self.assertRaises(PermissionError):
            model_gate.gate("vllm", REPO, {}, self.lab)

    def test_listed_repository_may_download(self):
        self.allow(f"# mine\n{REPO}  # small\n")
        self.assertEqual(model_gate.gate("vllm", REPO, {}, self.lab)["HF_HUB_OFFLINE"], "0")
        with self.assertRaises(PermissionError):
            model_gate.gate("vllm", REPO + "-other", {}, self.lab)

    def test_cached_repository_runs_offline(self):
        (self.lab / "hf/hub/models--org--Model-1.0/snapshots/abc").mkdir(parents=True)
        self.assertEqual(model_gate.gate("vllm", REPO, {}, self.lab)["HF_HUB_OFFLINE"], "1")

    def test_local_model_runs_offline(self):
        self.assertEqual(model_gate.gate("vllm", str(self.lab), {}, self.lab), model_gate.OFFLINE)
        self.assertEqual(model_gate.gate("llamacpp", "/m.gguf", {"ctx-size": 1}, self.lab), model_gate.OFFLINE)

    def test_llama_download_options(self):
        for key in ("hf-repo", "-hf", "hf_repo", "--hf-repo-draft", "--spec-draft-hf", "model-url", "-mu", "mmproj-url",
                    "docker-repo", "embd-gemma-default", "fim-qwen-7b-spec"):
            with self.subTest(key=key), self.assertRaises(PermissionError):
                model_gate.gate("llamacpp", "/m.gguf", {key: REPO}, self.lab)
        self.allow(REPO)
        self.assertEqual(model_gate.gate("llamacpp", "/m.gguf", {"hf-repo": REPO + ":Q4_K_M"}, self.lab), {})
        with self.assertRaises(PermissionError):
            model_gate.gate("llamacpp", "/m.gguf", {"model-url": "https://example.org/m.gguf"}, self.lab)

    def test_malformed_list_is_refused(self):
        self.allow("https://huggingface.co/org/Model\n")
        with self.assertRaises(ValueError):
            model_gate.gate("vllm", REPO, {}, self.lab)


if __name__ == "__main__":
    unittest.main()
