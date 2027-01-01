"""Keep runs off the network and let one command download, from the owner's list of allowed repositories.

Every run is launched with OFFLINE, so a server loads what is on this machine or fails. qwen-lab-fetch is the one place
that downloads. It reads models.allow in the lab directory: one Hugging Face repository per line, with # comments. A
missing or empty list allows none.
"""
import os
import re
from pathlib import Path

REPOSITORY = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._-]*")
# The model hub client, transformers and llama-server each read their own switch; the last keeps vLLM on the first.
OFFLINE = {"HF_HUB_OFFLINE": "1", "TRANSFORMERS_OFFLINE": "1", "LLAMA_ARG_OFFLINE": "1", "VLLM_USE_MODELSCOPE": "0"}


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


def require_allowed(repository, lab):
    """Raises PermissionError unless models.allow names the repository."""
    if repository not in allowed_models(lab):
        raise PermissionError(f"{repository} is not in {Path(lab) / 'models.allow'}; add it there to allow its download")


def is_local(model, env, lab):
    """Whether a path exists, read from the lab directory where a run starts, or the hub cache that a run with ENV reads holds a snapshot of the repository."""
    if Path(lab, os.path.expanduser(model)).exists():
        return True
    if not REPOSITORY.fullmatch(model):
        return False
    seen = {**os.environ, **env}
    home = seen.get("HF_HOME") or os.path.join(seen.get("XDG_CACHE_HOME") or "~/.cache", "huggingface")
    hub = seen.get("HF_HUB_CACHE") or seen.get("HUGGINGFACE_HUB_CACHE") or os.path.join(home, "hub")
    return any(Path(os.path.expanduser(os.path.expandvars(hub)), "models--" + model.replace("/", "--"), "snapshots").glob("*"))


def past_offline(argv, env):
    """What in a launch the switches do not stop: llama-server's Docker Hub option and cloud storage addresses."""
    words = [str(word) for word in argv] + [f"{key}={value}" for key, value in env.items()]
    return [word for word in words if word.split("=", 1)[0] in ("-dr", "--docker-repo", "LLAMA_ARG_DOCKER_REPO")
            or re.search(r"(?i)\b(s3|gs|az)://", word)]
