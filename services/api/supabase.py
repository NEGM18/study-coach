"""Stateless Supabase Auth, Data API and private Storage calls."""

import logging
from asyncio import to_thread
from collections.abc import AsyncIterator
from typing import BinaryIO
from uuid import UUID

import httpx
from fastapi import HTTPException

from services.api.config import Settings

LOGGER = logging.getLogger(__name__)
UPLOAD_CHUNK_BYTES = 1024 * 1024
RPC_ERRORS = {
    403: "Course membership required",
    404: "Question not found",
    409: "An attempt with this order already exists",
    410: "Invite expired",
    422: "The selected answer or request data is invalid",
}


def unauthorized() -> HTTPException:
    return HTTPException(401, "Valid bearer token required", headers={"WWW-Authenticate": "Bearer"})


async def upload_chunks(contents: BinaryIO) -> AsyncIterator[bytes]:
    while chunk := await to_thread(contents.read, UPLOAD_CHUNK_BYTES):
        yield chunk


class Supabase:
    def __init__(self, settings: Settings, client: httpx.AsyncClient) -> None:
        self.settings = settings
        self.client = client

    @property
    def server_headers(self) -> dict[str, str]:
        key = self.settings.service_role_key
        return {"apikey": key, "Authorization": f"Bearer {key}"}

    def user_headers(self, token: str) -> dict[str, str]:
        return {"apikey": self.settings.anon_key, "Authorization": f"Bearer {token}"}

    async def request(self, method: str, path: str, **kwargs: object) -> httpx.Response:
        try:
            return await self.client.request(method, path, **kwargs)
        except httpx.RequestError:
            raise HTTPException(503, "Backend temporarily unavailable") from None

    @staticmethod
    def payload(response: httpx.Response) -> object:
        if not response.is_success:
            raise HTTPException(503, "Backend temporarily unavailable")
        try:
            return response.json()
        except ValueError:
            raise HTTPException(502, "Invalid response from backend") from None

    async def verify_user(self, token: str) -> str:
        response = await self.request("GET", "/auth/v1/user", headers=self.user_headers(token))
        if response.status_code in {400, 401, 403, 422}:
            raise unauthorized()
        user = self.payload(response)
        if not isinstance(user, dict) or not isinstance(user.get("id"), str):
            raise unauthorized()
        try:
            return str(UUID(user["id"]))
        except ValueError:
            raise unauthorized() from None

    async def select(self, table: str, token: str, **params: str) -> list[dict]:
        response = await self.request(
            "GET", f"/rest/v1/{table}", headers=self.user_headers(token), params=params
        )
        rows = self.payload(response)
        if not isinstance(rows, list) or not all(isinstance(row, dict) for row in rows):
            raise HTTPException(502, "Invalid response from backend")
        return rows

    async def insert_ignore_duplicates(
        self, table: str, token: str, row: dict[str, object], *, on_conflict: str
    ) -> None:
        response = await self.request(
            "POST",
            f"/rest/v1/{table}",
            headers={**self.user_headers(token), "Prefer": "resolution=ignore-duplicates,return=minimal"},
            params={"on_conflict": on_conflict},
            json=row,
        )
        if response.status_code in {401, 403}:
            raise HTTPException(403, "Not allowed")
        if not response.is_success:
            raise HTTPException(503, "Backend temporarily unavailable")

    async def try_rpc(self, function: str, arguments: dict) -> bool:
        """Call an optional server function; report failure instead of raising."""
        try:
            response = await self.request(
                "POST", f"/rest/v1/rpc/{function}", headers=self.server_headers, json=arguments
            )
        except HTTPException:
            return False
        if not response.is_success:
            LOGGER.warning("Optional function %s failed with %s", function, response.status_code)
        return response.is_success

    async def rpc(self, function: str, arguments: dict) -> dict:
        response = await self.request(
            "POST", f"/rest/v1/rpc/{function}", headers=self.server_headers, json=arguments
        )
        if response.status_code in RPC_ERRORS:
            raise HTTPException(response.status_code, RPC_ERRORS[response.status_code])
        result = self.payload(response)
        if not isinstance(result, dict):
            raise HTTPException(502, "Invalid response from backend")
        return result

    async def share_lecture(self, arguments: dict) -> dict | None:
        """The class's lecture for this exact file (migration 0014), or None.

        None too when the lookup fails or the function is missing (migration not applied), so an upload is
        never blocked by it: the file is then processed as a new lecture.
        """
        try:
            response = await self.request(
                "POST", "/rest/v1/rpc/api_share_lecture", headers=self.server_headers, json=arguments
            )
        except HTTPException:
            return None
        if response.status_code == 403:
            raise HTTPException(403, RPC_ERRORS[403])
        if not response.is_success:
            LOGGER.warning("Shared lecture lookup failed with %s", response.status_code)
            return None
        if not response.content.strip():
            return None
        result = self.payload(response)
        return result if isinstance(result, dict) else None

    async def upload(self, path: str, contents: BinaryIO, size: int, media_type: str) -> None:
        response = await self.request(
            "POST",
            f"/storage/v1/object/{self.settings.lecture_bucket}/{path}",
            headers={
                **self.server_headers,
                "Content-Type": media_type,
                "Content-Length": str(size),
                "x-upsert": "false",
            },
            content=upload_chunks(contents),
        )
        if response.status_code == 413:
            raise HTTPException(413, "Lecture exceeds the upload limit")
        if not response.is_success:
            raise HTTPException(503, "Lecture storage temporarily unavailable")

    async def remove_upload(self, path: str) -> None:
        try:
            response = await self.request(
                "DELETE",
                f"/storage/v1/object/{self.settings.lecture_bucket}",
                headers=self.server_headers,
                json={"prefixes": [path]},
            )
        except HTTPException:
            LOGGER.warning("Could not clean up rejected lecture upload")
        else:
            if not response.is_success:
                LOGGER.warning("Could not clean up rejected lecture upload")
