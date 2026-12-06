import logging
import os
import sys

import httpx
import pytest

from app.main import app
from app.services.backup_signature import main


def test_signature_rejects_modified_backup(tmp_path, monkeypatch):
    private, public, dump, sig = (tmp_path / n for n in ("key", "pub", "dump", "sig"))
    dump.write_bytes(b"example dump")

    def run(*args):
        monkeypatch.setattr(sys, "argv", ["backup_signature", *map(str, args)])
        main()

    run("keygen", private, public)
    if os.name != "nt":
        assert private.stat().st_mode & 0o077 == 0
    run("sign", private, dump, sig)
    run("verify", public, dump, sig)
    dump.write_bytes(b"modified dump")
    with pytest.raises(SystemExit) as exc:
        run("verify", public, dump, sig)
    assert exc.value.code == 1


@pytest.mark.anyio
async def test_access_log_hides_request_data(caplog):
    caplog.set_level(logging.INFO, logger="uvicorn.error.usus.access")
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app), base_url="http://test"
    ) as client:
        res = await client.get(
            "/api/v1/auth/me?example=private-value",
            headers={"Authorization": "Bearer private-token"},
        )
    assert res.status_code == 401
    records = [r.message for r in caplog.records if r.name.endswith("usus.access")]
    assert records == ["auth_denegada metodo=GET ruta=/api/v1/auth/me estado=401"]
