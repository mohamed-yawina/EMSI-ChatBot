"""Dry-run-first targeted sync of one manually verified image caption to Qdrant.

No vectors are recalculated. The script only uses Qdrant set_payload. Apply
changes only after reviewing the dry-run output, with the explicit --apply flag.
"""

from __future__ import annotations

import argparse
import json
import uuid
from pathlib import Path

from qdrant_client import QdrantClient, models


MANIFEST_PATH = Path(__file__).with_name("verified_image_captions.json")
COLLECTION = "emsi_images"


def _load_target(image_id: str) -> dict:
    rows = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    matches = [row for row in rows if row.get("id") == image_id]
    if len(matches) != 1:
        raise RuntimeError(f"Expected exactly one metadata entry for {image_id}.")
    item = matches[0]
    provenance = item.get("caption_provenance", {})
    if not (
        item.get("caption_verified") is True
        and isinstance(item.get("caption"), str)
        and item["caption"].strip()
        and provenance.get("method") == "manual_pdf_layout_review"
        and provenance.get("page") == item.get("page")
        and provenance.get("document") == item.get("source")
        and isinstance(provenance.get("evidence_text"), str)
        and provenance["evidence_text"].strip()
    ):
        raise RuntimeError("The manifest caption lacks the expected documentary provenance.")
    return item


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image-id", required=True, help="Existing metadata id, for example image_6.")
    parser.add_argument("--qdrant-url", default="http://127.0.0.1:6333")
    parser.add_argument("--apply", action="store_true", help="Write the payload update; default is dry-run.")
    args = parser.parse_args()

    item = _load_target(args.image_id)
    point_id = str(uuid.uuid5(uuid.NAMESPACE_URL, f"{COLLECTION}:{item['id']}"))
    client = QdrantClient(url=args.qdrant_url, timeout=10)
    points, _ = client.scroll(
        collection_name=COLLECTION,
        scroll_filter=models.Filter(must=[models.FieldCondition(
            key="original_id", match=models.MatchValue(value=item["id"]),
        )]),
        limit=2,
        with_payload=True,
        with_vectors=False,
    )
    if len(points) != 1 or str(points[0].id) != point_id:
        raise RuntimeError("Qdrant must contain exactly the expected image point; no update made.")

    current = points[0].payload or {}
    if (
        current.get("source") != item["source"]
        or current.get("page") != item["page"]
        or str(current.get("path", "")).replace("\\", "/") != item["path"]
    ):
        raise RuntimeError("Qdrant source, page or asset differs from the reviewed manifest.")
    caption = item["caption"]
    if current.get("caption_verified") is True and current.get("caption") != caption:
        raise RuntimeError("Refusing to overwrite a different verified Qdrant caption.")

    payload = {
        "caption": caption,
        "caption_verified": True,
        "caption_provenance": item["caption_provenance"],
    }
    already_synced = all(current.get(key) == value for key, value in payload.items())
    print(json.dumps({
        "collection": COLLECTION,
        "original_id": item["id"],
        "point_id": point_id,
        "source": item["source"],
        "page": item["page"],
        "caption": caption,
        "current_caption": current.get("caption"),
        "current_caption_verified": current.get("caption_verified"),
        "current_caption_provenance": current.get("caption_provenance"),
        "already_synced": already_synced,
        "mode": "apply" if args.apply else "dry-run",
        "would_update": not already_synced,
    }, ensure_ascii=False, indent=2))

    if args.apply and not already_synced:
        client.set_payload(collection_name=COLLECTION, payload=payload, points=[point_id], wait=True)
        print("Qdrant payload updated; vectors were not changed.")
    elif args.apply:
        print("Qdrant payload already matches; no update needed.")
    else:
        print("Dry-run only. Re-run with --apply after explicit approval to write this payload.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
