"""Which model version the worker really runs, and whether that version's weights are on disk.

The registry picks a version from the *_MODEL_VERSION env vars. A trained version whose weights were never
pulled would fail on the first job, so at start-up the worker checks each wanted version's weights (paths come
from the model's own YAML config, named in services/worker/config.yaml) and steps down when they are missing:
knowledge v2 -> v1 -> stub, speech v1 -> stub, topics v1 -> stub. The step-down is logged at ERROR level and
reported by GET /health as `degraded`, so a broken deployment is visible instead of silent. The registry
itself is unchanged: a configured knowledge version that cannot load still raises there.
"""

import logging
import os
import subprocess
from collections.abc import Mapping, MutableMapping
from dataclasses import asdict, dataclass
from pathlib import Path

import yaml

from ml_core.registry import MODEL_ENV_VARS, STUB_VERSION, available_versions, resolve_version

LOGGER = logging.getLogger(__name__)
REPO_ROOT = Path(__file__).resolve().parents[2]
CONFIG_OVERRIDE_ENV = {
    "knowledge": "KNOWLEDGE_MODEL_CONFIG",
    "speech": "SPEECH_MODEL_CONFIG",
    "topics": "TOPICS_CONFIG_PATH",
}


@dataclass(frozen=True)
class ModelChoice:
    """What was asked for, what runs, and the weights path that was missing (if any)."""

    model: str
    wanted: str
    active: str
    missing: str | None

    @property
    def is_degraded(self) -> bool:
        return self.active != self.wanted

    def as_dict(self) -> dict:
        return {**asdict(self), "degraded": self.is_degraded}


def weights_path(model: str, version: str, model_configs: Mapping[str, Mapping[str, str]]) -> Path | None:
    """Where `version` of `model` keeps its weights, read from the model's YAML config (None for the stub)."""
    if version == STUB_VERSION:
        return None
    override = os.environ.get(CONFIG_OVERRIDE_ENV[model], "").strip()
    named = model_configs.get(model, {}).get(version)
    if not named and not override:
        raise ValueError(f"services/worker/config.yaml has no model_configs entry for {model} {version}")
    config_path = Path(override or named)
    if not config_path.is_absolute():
        config_path = REPO_ROOT / config_path
    config = yaml.safe_load(config_path.read_text(encoding="utf-8")) or {}
    if model == "knowledge":
        return (config_path.parent / config["model_path"]).resolve()
    if model == "speech":
        return (config_path.parent / config["model_dir"]).resolve()
    raw = Path(config[version]["model_path"])
    return raw if raw.is_absolute() else (REPO_ROOT / raw).resolve()


def _candidates(model: str, wanted: str) -> list[str]:
    """`wanted`, then older trained versions (knowledge only), then the stub."""
    trained = [v for v in available_versions(model) if v != STUB_VERSION]
    if wanted == STUB_VERSION or wanted not in trained:
        return [STUB_VERSION]
    if model == "knowledge":
        older = sorted((v for v in trained if v < wanted), reverse=True)
        return [wanted, *older, STUB_VERSION]
    return [wanted, STUB_VERSION]


def choose(model: str, model_configs: Mapping[str, Mapping[str, str]], env: Mapping[str, str]) -> ModelChoice:
    wanted = resolve_version(model, env)
    missing: list[str] = []
    for version in _candidates(model, wanted):
        path = weights_path(model, version, model_configs)
        if path is None or path.exists():
            return ModelChoice(model, wanted, version, ", ".join(missing) or None)
        missing.append(str(path.relative_to(REPO_ROOT) if path.is_relative_to(REPO_ROOT) else path))
    return ModelChoice(model, wanted, STUB_VERSION, ", ".join(missing) or None)


def apply_choices(
    model_configs: Mapping[str, Mapping[str, str]], env: MutableMapping[str, str] | None = None
) -> dict[str, ModelChoice]:
    """Pick each model's runnable version and write it back to the env var the registry reads."""
    target = os.environ if env is None else env
    choices = {model: choose(model, model_configs, target) for model in MODEL_ENV_VARS}
    for model, choice in choices.items():
        target[MODEL_ENV_VARS[model]] = choice.active
        if choice.is_degraded:
            LOGGER.error(
                "%s: wanted %s but its weights are missing (%s); running %s",
                model,
                choice.wanted,
                choice.missing,
                choice.active,
            )
        else:
            LOGGER.info("%s: running %s", model, choice.active)
    return choices


def pull_missing_weights(model_configs: Mapping[str, Mapping[str, str]], env: Mapping[str, str]) -> list[str]:
    """`dvc pull` the weights of every wanted version that is not on disk; returns the pointers pulled.

    Runs only when GDRIVE_CREDENTIALS_DATA is set (the DVC remote is the team's Google Drive folder). A pull
    that fails is logged; the step-down in apply_choices() then decides what runs.
    """
    if not env.get("GDRIVE_CREDENTIALS_DATA", "").strip():
        return []
    pointers = []
    for model in MODEL_ENV_VARS:
        for version in _candidates(model, resolve_version(model, env)):
            path = weights_path(model, version, model_configs)
            if path is None or path.exists():
                break
            model_dir = path if path.suffix == "" else path.parent
            pointer = model_dir.with_name(model_dir.name + ".dvc")
            if pointer.exists():
                pointers.append(str(pointer.relative_to(REPO_ROOT)))
    pulled: list[str] = []
    if not pointers:
        return pulled
    if env.get("GDRIVE_USE_SERVICE_ACCOUNT", "").strip().lower() in {"1", "true", "yes"}:
        remote = subprocess.run(["dvc", "remote", "default"], cwd=REPO_ROOT, capture_output=True, text=True)
        name = remote.stdout.strip()
        if name:
            subprocess.run(
                ["dvc", "remote", "modify", "--local", name, "gdrive_use_service_account", "true"],
                cwd=REPO_ROOT,
                capture_output=True,
                check=False,
            )
    for pointer in dict.fromkeys(pointers):
        LOGGER.info("pulling %s from the DVC remote", pointer)
        result = subprocess.run(["dvc", "pull", pointer], cwd=REPO_ROOT, capture_output=True, text=True)
        if result.returncode == 0:
            pulled.append(pointer)
        else:
            LOGGER.error("dvc pull %s failed: %s", pointer, result.stderr.strip()[-500:])
    return pulled
