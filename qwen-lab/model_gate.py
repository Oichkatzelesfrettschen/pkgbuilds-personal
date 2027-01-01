"""Decide whether a run may download a model, from the owner's list of allowed repositories.

The list is models.allow in the lab directory: one Hugging Face repository per line, with # comments. A missing or
empty list allows none. vLLM downloads the repository a profile names; llama-server downloads through its own options.
"""
import os
import re
from pathlib import Path

REPOSITORY = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*")
OFFLINE = {"HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1", "LLAMA_ARG_OFFLINE": "1"}
ONLINE = {"HF_HUB_OFFLINE": "0", "TRANSFORMERS_OFFLINE": "0"}


def allowed_models(lab):
    """The repositories models.allow lists. A line that is no repository name raises ValueError."""
    path = Path(lab) / "models.allow"
    if not path.exists():
        return set()
    names = set()
    for line in path.read_text().splitlines():
        name = line.split("#", 1)[0].strip()
        if name and not REPOSITORY.fullmatch(name):
            raise ValueError(f"{path}: {name!r} is no repository name")
        if name:
            names.add(name)
    return names


def is_cached(repository):
    home = os.environ.get("HF_HOME") or os.path.expanduser("~/.cache/huggingface")
    hub = os.environ.get("HF_HUB_CACHE") or os.path.join(home, "hub")
    return any(Path(hub, "models--" + repository.replace("/", "--"), "snapshots").glob("*"))


def fetches(key):
    """Whether a llama-server option names something to download."""
    name = key.lstrip("-").replace("_", "-")
    return (name.startswith(("hf", "fim-qwen")) or "-hf" in name or name.endswith(("-url", "-default"))
            or name in ("mu", "mmu", "dr", "docker-repo"))


def gate(backend, model, args, lab):
    """Returns the environment a run gets. Raises PermissionError for a download the list does not allow."""
    allowed = allowed_models(lab)
    hint = f"add the repository to {Path(lab) / 'models.allow'} to allow its download"
    if backend == "vllm":
        if Path(os.path.expanduser(model)).exists():
            return dict(OFFLINE)
        if model in allowed:
            return dict(ONLINE)
        if is_cached(model):
            return dict(OFFLINE)
        raise PermissionError(f"{model} is not on this machine and not allowed; {hint}")
    wanted = [(key, value) for key, value in args.items() if fetches(key) and value not in (False, None)]
    for key, value in wanted:
        if str(value).split(":", 1)[0] not in allowed:
            raise PermissionError(f"option {key} would download {value}; {hint}")
    return {} if wanted else dict(OFFLINE)
