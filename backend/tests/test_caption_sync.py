import json
import sys
import uuid
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import Mock

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from scripts import sync_verified_image_caption as sync


@pytest.mark.parametrize("apply", [False, True])
def test_matching_caption_is_already_synced(monkeypatch, capsys, apply):
    item = json.loads(sync.MANIFEST_PATH.read_text(encoding="utf-8"))[0]
    point_id = uuid.uuid5(uuid.NAMESPACE_URL, f"{sync.COLLECTION}:{item['id']}")
    client = Mock()
    client.scroll.return_value = ([SimpleNamespace(id=point_id, payload=item)], None)
    monkeypatch.setattr(sync, "QdrantClient", lambda **kwargs: client)
    argv = ["sync_verified_image_caption.py", "--image-id", item["id"]]
    if apply:
        argv.append("--apply")
    monkeypatch.setattr(sys, "argv", argv)

    assert sync.main() == 0
    report, _ = json.JSONDecoder().raw_decode(capsys.readouterr().out)
    assert report["already_synced"] is True
    assert report["would_update"] is False
    client.set_payload.assert_not_called()
