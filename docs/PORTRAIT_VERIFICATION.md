# Verify portrait retrieval

## Caption sync

`backend/scripts/verified_image_captions.json` preserves the manually reviewed caption and provenance in Git. With a backend Python environment and the existing Qdrant index, run from the repository root:

```powershell
& .\backend\.venv\Scripts\python.exe .\backend\scripts\sync_verified_image_caption.py --image-id image_6
```

Review the current payload in the output. If it needs correction, run the same command with `--apply`. The script checks the point ID, source, page and asset path, and refuses to overwrite a different verified caption. It updates only the caption payload fields and skips an already matching point. The existing image asset and extracted text must still be available in `data/processed`. After a write, restart the backend to clear cached CLIP candidates. Use a new message or conversation to avoid replaying a saved reply.

## PowerShell diagnostics

```powershell
docker compose ps -a
Get-FileHash backend/app/main.py,backend/app/rag/clip_worker.py,data/processed/Brochure-EMSI/image_metadata.json
docker compose exec -T backend sha256sum app/main.py app/rag/clip_worker.py /app/data/processed/Brochure-EMSI/image_metadata.json
docker compose logs --since 5m backend | Select-String 'CLIP pertinence|ram_gate|candidate_filtering|qdrant_positive_query'
Invoke-RestMethod http://127.0.0.1:8000/api/cache/stats
```

If the image is stale, run `docker compose up -d --build --no-deps backend` and compare hashes again. Leave the Qdrant and model-cache volumes in place.

In Flutter, sign in with a test account, open a new conversation and enable images. Ask for the director general's portrait by title and by name, then ask `sa photo` after an unambiguous reference. Expect `image_6` and a page 5 citation. Ask for an unrelated name or `le directeur adjoint` and expect no portrait. Ask for a laboratory photo and check the result against its brochure page. Ask a text-only curriculum question and confirm the sources and empty image list.

Flutter sends `include_images` and a stable `request_id` to authenticated conversation chat. FastAPI verifies ownership, loads history and can replay the reply for a reused ID. For new requests, intent activates CPU text retrieval and then CLIP with verified-caption filtering. The worker logs candidate counts and scores. The API validates verified captions against same-page documentary evidence even when it reuses cached CLIP candidates. A negative portrait result can be a valid abstention. Check the RAM gate and candidate diagnostics before changing ranking or evidence rules.
