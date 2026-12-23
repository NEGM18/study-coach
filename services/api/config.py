"""Read backend configuration from the process environment."""

import os
import re
from dataclasses import dataclass, field

import httpx

# Supabase Free caps one upload at 50 MB; an hour of lecture audio as m4a is usually 30-60 MB.
DEFAULT_MAX_UPLOAD_BYTES = 50_000_000
# A class invite opens the app at <base>/<code>. Override with an https page once the app
# has a verified domain (Android App Links / iOS universal links).
DEFAULT_INVITE_LINK_BASE = "studycoach://app/join"


@dataclass(frozen=True)
class Settings:
    supabase_url: str
    anon_key: str = field(repr=False)
    service_role_key: str = field(repr=False)
    lecture_bucket: str
    max_upload_bytes: int = DEFAULT_MAX_UPLOAD_BYTES
    invite_link_base: str = DEFAULT_INVITE_LINK_BASE

    def __post_init__(self) -> None:
        url = httpx.URL(self.supabase_url)
        local = url.host in {"localhost", "127.0.0.1", "::1"}
        if not url.host or not (url.scheme == "https" or (url.scheme == "http" and local)):
            raise ValueError("SUPABASE_URL must use HTTPS or local HTTP")
        if url.userinfo or url.query or url.fragment or url.path not in {"", "/"}:
            raise ValueError("SUPABASE_URL must be the project origin")
        if not re.fullmatch(r"[a-zA-Z0-9_-]+", self.lecture_bucket):
            raise ValueError("SUPABASE_LECTURE_BUCKET must be a bucket name")
        if self.max_upload_bytes < 1:
            raise ValueError("MAX_LECTURE_UPLOAD_BYTES must be a positive integer")
        if not re.fullmatch(r"(https://|studycoach://)[A-Za-z0-9._~/-]+", self.invite_link_base):
            raise ValueError("INVITE_LINK_BASE must be an https:// or studycoach:// link")

    @classmethod
    def from_env(cls) -> "Settings | None":
        keys = ("SUPABASE_URL", "SUPABASE_ANON_KEY", "SUPABASE_SERVICE_ROLE_KEY", "SUPABASE_LECTURE_BUCKET")
        values = [os.environ.get(key, "").strip() for key in keys]
        if not any(values):
            return None
        missing = [key for key, value in zip(keys, values, strict=True) if not value]
        if missing:
            raise ValueError(f"Missing configuration: {', '.join(missing)}")
        limit = int(os.environ.get("MAX_LECTURE_UPLOAD_BYTES") or DEFAULT_MAX_UPLOAD_BYTES)
        link_base = os.environ.get("INVITE_LINK_BASE", "").strip().rstrip("/") or DEFAULT_INVITE_LINK_BASE
        return cls(*values, max_upload_bytes=limit, invite_link_base=link_base)
