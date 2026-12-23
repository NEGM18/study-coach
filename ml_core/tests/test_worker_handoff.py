"""Edge Function -> worker hand-off (gaps.md F12-F15): model step-down, the HTTP door and job payloads."""

import threading
from pathlib import Path

import pytest

from ml_core.schemas import Attempt, StudyPlanItem, Topic, TopicMastery
from services.worker import main, models
from services.worker.server import handle

TOPICS = [Topic(1, 7, "Scheduling"), Topic(2, 7, "Memory")]
SETTINGS = {
    "poll_seconds": 0,
    "max_tries": 2,
    "error_chars": 40,
    "heartbeat_seconds": 30,
    "study_plan": {"target_mastery": 0.75, "minutes": {"assess": 10, "practice": 20, "review": 5}},
}


def write_configs(tmp_path: Path, present: set[str]) -> dict[str, dict[str, str]]:
    """Model configs whose weights exist only for the names in `present`."""
    configs: dict[str, dict[str, str]] = {"knowledge": {}, "speech": {}, "topics": {}}
    for name in ("knowledge_model_v1", "knowledge_model_v2", "speech_model_v1", "topics_model_v1"):
        if name in present:
            (tmp_path / name).mkdir()
            (tmp_path / name / "model.pkl").write_bytes(b"x")
    for version in ("v1", "v2"):
        path = tmp_path / f"knowledge_{version}.yaml"
        path.write_text(f"model_path: knowledge_model_{version}/model.pkl\n", encoding="utf-8")
        configs["knowledge"][version] = str(path)
    speech = tmp_path / "speech_v1.yaml"
    speech.write_text("model_dir: speech_model_v1\n", encoding="utf-8")
    configs["speech"]["v1"] = str(speech)
    topics = tmp_path / "topics.yaml"
    topics.write_text(f"v1:\n  model_path: {tmp_path / 'topics_model_v1' / 'model.pkl'}\n", encoding="utf-8")
    configs["topics"]["v1"] = str(topics)
    return configs


@pytest.fixture(autouse=True)
def clean_env(monkeypatch: pytest.MonkeyPatch) -> None:
    for var in (
        "KNOWLEDGE_MODEL_VERSION",
        "SPEECH_MODEL_VERSION",
        "TOPICS_MODEL_VERSION",
        "KNOWLEDGE_MODEL_CONFIG",
        "SPEECH_MODEL_CONFIG",
        "TOPICS_CONFIG_PATH",
    ):
        monkeypatch.delenv(var, raising=False)


def test_versions_with_weights_run_as_asked(tmp_path: Path) -> None:
    configs = write_configs(tmp_path, {"knowledge_model_v2", "speech_model_v1", "topics_model_v1"})
    env = {"KNOWLEDGE_MODEL_VERSION": "v2", "SPEECH_MODEL_VERSION": "v1", "TOPICS_MODEL_VERSION": "v1"}
    choices = models.apply_choices(configs, env)
    assert {m: c.active for m, c in choices.items()} == {"knowledge": "v2", "speech": "v1", "topics": "v1"}
    assert not any(c.is_degraded for c in choices.values())


def test_missing_knowledge_v2_steps_down_to_shipped_v1(tmp_path: Path) -> None:
    configs = write_configs(tmp_path, {"knowledge_model_v1"})
    env = {"KNOWLEDGE_MODEL_VERSION": "v2"}
    choice = models.apply_choices(configs, env)["knowledge"]
    assert (choice.wanted, choice.active) == ("v2", "v1")
    assert choice.missing and choice.missing.endswith("knowledge_model_v2/model.pkl")
    assert "knowledge_model_v1" not in choice.missing
    assert env["KNOWLEDGE_MODEL_VERSION"] == "v1"  # what the registry now reads


def test_missing_speech_and_topics_weights_fall_back_to_the_stub(tmp_path: Path) -> None:
    configs = write_configs(tmp_path, set())
    env = {"KNOWLEDGE_MODEL_VERSION": "v2", "SPEECH_MODEL_VERSION": "v1", "TOPICS_MODEL_VERSION": "v1"}
    choices = models.apply_choices(configs, env)
    assert {m: c.active for m, c in choices.items()} == {
        "knowledge": "stub",
        "speech": "stub",
        "topics": "stub",
    }
    assert all(c.as_dict()["degraded"] for c in choices.values())


def test_unset_versions_stay_on_the_stub(tmp_path: Path) -> None:
    choices = models.apply_choices(write_configs(tmp_path, set()), {})
    assert all(c.active == "stub" and not c.is_degraded for c in choices.values())


def test_repo_configs_point_at_the_dvc_model_folders() -> None:
    configs = {
        "knowledge": {
            "v1": "ml/knowledge/configs/predict.yaml",
            "v2": "ml/knowledge/configs/predict_v2.yaml",
        },
        "speech": {"v1": "ml/speech/configs/predict_v1.yaml"},
        "topics": {"v1": "ml/topics/configs/topics_config.yaml"},
    }
    assert models.weights_path("knowledge", "v2", configs).parts[-2] == "knowledge_model_v2"
    assert models.weights_path("speech", "v1", configs).name == "speech_model_v1"
    assert models.weights_path("topics", "v1", configs).parts[-2] == "topics_model_v1"
    for pointer in ("knowledge_model_v1", "speech_model_v1", "topics_model_v1"):
        assert (models.REPO_ROOT / "ml/data/models" / f"{pointer}.dvc").is_file()


def test_no_dvc_pull_without_drive_credentials(tmp_path: Path) -> None:
    assert models.pull_missing_weights(write_configs(tmp_path, set()), {"SPEECH_MODEL_VERSION": "v1"}) == []


class FakeDB:
    def __init__(self, jobs: dict[int, dict]) -> None:
        self.jobs = jobs
        self.payloads: list[dict] = []
        self.finished: list[tuple[int, str, str | None]] = []
        self.mastery: dict[tuple[str, int], float] = {}

    def job(self, job_id: int) -> dict | None:
        return self.jobs.get(job_id)

    def claim_job_by_id(self, job_id: int, tries: int) -> dict | None:
        job = self.jobs[job_id]
        if job["status"] != "pending" or job["tries"] != tries:
            return None
        job.update(status="running", tries=tries + 1)
        return dict(job)

    def save_job_payload(self, job_id: int, payload: dict) -> None:
        self.payloads.append(dict(payload))

    def finish_job(self, job_id: int, status: str, error: str | None = None) -> None:
        self.finished.append((job_id, status, error))
        self.jobs[job_id]["status"] = status

    def set_lecture_status(self, lecture_id: int, status: str) -> None:
        pass

    def attempts(self, user_id: str) -> list[Attempt]:
        return [Attempt(user_id, 1, 5, 1, True), Attempt(user_id, 1, 6, 2, True)]

    def topic_course(self, topic_id: int) -> int:
        return 7

    def course_mastery(self, user_id: str, course_id: int) -> list[TopicMastery]:
        return []

    def course_topics(self, course_id: int) -> list[Topic]:
        return TOPICS

    def save_mastery_and_plan(
        self, course_id: int, mastery: TopicMastery, previous: list[TopicMastery], plan: list[StudyPlanItem]
    ) -> int:
        self.mastery[(mastery.user_id, mastery.topic_id)] = mastery.mastery
        return len(plan)


def quiz_job(status: str = "pending") -> dict:
    return {
        "job_id": 5,
        "job_type": "quiz_attempt",
        "status": status,
        "tries": 0,
        "created_by": "u1",
        "payload": {"topic_id": 1, "course_id": 7},
        "lecture_id": None,
    }


def call(
    db: FakeDB, method: str, path: str, auth: str = "Bearer s3cret", wake: threading.Event | None = None
):
    choices = models.apply_choices({}, {})
    return handle(
        method,
        path,
        auth,
        db=db,
        settings=SETTINGS,
        choices=choices,
        secret="s3cret",
        wake=wake or threading.Event(),
        run_claimed=main.run_claimed,
    )


def test_health_reports_the_running_versions() -> None:
    status, body = call(FakeDB({}), "GET", "/health", auth="")
    assert status == 200 and body["status"] == "ok"
    assert body["models"]["knowledge"]["active"] == "stub"


def test_run_needs_the_shared_secret() -> None:
    db = FakeDB({5: quiz_job()})
    assert call(db, "POST", "/jobs/5/run", auth="Bearer wrong")[0] == 401
    assert call(db, "POST", "/jobs/5/run", auth="")[0] == 401
    assert db.jobs[5]["status"] == "pending"


def test_quiz_job_runs_model_a_right_away() -> None:
    db = FakeDB({5: quiz_job()})
    status, body = call(db, "POST", "/jobs/5/run")
    assert status == 200 and body["status"] == "done" and body["path"] == "worker"
    assert db.finished == [(5, "done", None)]
    assert 0.0 <= db.mastery[("u1", 1)] <= 1.0


def test_quiz_job_someone_else_has_is_not_run_twice() -> None:
    db = FakeDB({5: quiz_job("running")})
    assert call(db, "POST", "/jobs/5/run")[0] == 409
    assert db.finished == []


def test_lecture_job_wakes_the_poll_loop() -> None:
    db = FakeDB({9: {"job_id": 9, "job_type": "lecture_audio", "status": "pending", "tries": 0}})
    wake = threading.Event()
    status, body = call(db, "POST", "/jobs/9/run", wake=wake)
    assert status == 202 and body["path"] == "worker" and wake.is_set()
    done = FakeDB({9: {"job_id": 9, "job_type": "lecture_audio", "status": "done", "tries": 1}})
    assert call(done, "POST", "/jobs/9/run")[0] == 409


def test_unknown_routes_and_jobs_are_404() -> None:
    assert call(FakeDB({}), "POST", "/jobs/77/run")[0] == 404
    assert call(FakeDB({}), "GET", "/jobs/77/run")[0] == 404


def test_jobs_on_the_gemini_path_are_left_to_the_edge_function() -> None:
    job = {
        "job_id": 3,
        "job_type": "lecture_audio",
        "tries": 1,
        "lecture_id": 20,
        "payload": {"path": "gemini"},
    }
    db = FakeDB({3: job})
    assert main.run_claimed(db, job, SETTINGS) is False
    assert db.finished == [] and db.payloads == []


def test_lecture_payload_records_the_worker_path_and_models(monkeypatch: pytest.MonkeyPatch) -> None:
    def fake_process(job: dict, db: FakeDB, settings: dict, progress) -> str:
        for stage in ("reading", "topics", "summary"):
            progress(stage)
        return "ok"

    monkeypatch.setattr(main, "process_job", fake_process)
    monkeypatch.setenv("SPEECH_MODEL_VERSION", "v1")
    job = {
        "job_id": 4,
        "job_type": "lecture_audio",
        "tries": 1,
        "lecture_id": 20,
        "payload": {"media": "audio/mp4"},
    }
    db = FakeDB({4: job})
    assert main.run_claimed(db, job, SETTINGS) is True
    assert [p.get("stage") for p in db.payloads] == [None, "reading", "topics", "summary", "done"]
    assert all(p["path"] == "worker" and p["media"] == "audio/mp4" for p in db.payloads)
    assert db.payloads[-1]["models"]["speech"] == "v1"
