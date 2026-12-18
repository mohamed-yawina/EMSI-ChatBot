# EMSI-ChatBot contributor guidance

## Architecture and entry points

- `backend/app/main.py` (`app.main:app`) owns FastAPI routing, chat orchestration and the heavy-work lock. `mobile/lib/main.dart` starts the Flutter client. Client HTTP contracts live in `mobile/lib/services/chat_api_service.dart` and `mobile/lib/models/`.
- `backend/app/rag/retriever.py`, `ranking_policy.py`, `conversation.py` and `program_evidence.py` handle BGE-M3/Qdrant text retrieval, ranking, follow-up resolution and source-based program extraction. `isolated_retriever.py` and `search_worker.py` manage text model execution.
- `backend/app/rag/isolated_clip.py` and `clip_worker.py` retrieve brochure images. `image_intent.py`, `image_evidence.py` and `image_utils.py` gate image intent, validate evidence and resolve asset URLs.
- `backend/app/services/groq_service.py` generates text answers with source references. `unavailable_answer.py` handles insufficient evidence. `vision_service.py` handles private uploads and Groq Vision. `conversation_store.py` persists owner-scoped turns in Supabase.
- `backend/app/rag/tools.py` creates request-scoped LangChain tools (`search_documents`, `search_images`, `analyze_image`). Use fully resolved questions and the existing retrieval lock. Bind upload bytes only after caller authorization, keep tracing disabled for private data and treat observations as visual evidence.
- `backend/app/services/agent_service.py` exposes `run_agent()` with Groq local tool selection, evidence checks and bounded corrective retrieval. Keep graph state request-local, permit only intent-scoped tools, and use the existing retrieval lock and evidence guards. `use_react=False` retains the deterministic baseline.
- `backend/app/services/mcp_server.py` and `mcp_client.py` expose and discover the three existing read-only tools via the embedded MCP SDK transport. Use request-local servers and authorized upload bytes. The agent uses MCP by default (`use_mcp=False` keeps direct invocation). Keep the transport in the existing process to preserve model locks.
- `backend/app/api/{auth,conversations}.py` and `backend/app/security/supabase_jwt.py` protect authenticated routes. Supabase migrations and RLS policies live under `supabase/migrations/`.
- Preserve anonymous `POST /api/chat` and authenticated `POST /api/conversations/{conversation_id}/chat` and `/vision` compatibility. Chat responses use `answer`, `sources` and `images`. Persistent requests use a stable `request_id` UUID. Keep `/images/{image_path}` limited to brochure assets.

## Stack and local development

- Windows/PowerShell, Python 3.11 in Docker, FastAPI/Pydantic, Uvicorn, CPU PyTorch, sentence-transformers, Transformers, PyMuPDF and Pillow. Qdrant uses `emsi_text` and `emsi_images`. Flutter runs on web/mobile. Supabase provides Auth, Postgres/PostgREST and private Storage. Groq provides text generation and upload vision.
- Dependency manifest is `backend/requirements.txt`. `Dockerfile.backend` installs CPU-only PyTorch. `docker-compose.yml` runs Qdrant, FastAPI and Flutter Web. Readiness checks `/health` and both existing collections. Compose mounts `data/processed` read-only and preserves named Qdrant and Hugging Face cache volumes.
- From the root, start the documented full local stack with `docker compose up -d --build`, then inspect with `docker compose ps`. For native FastAPI, use `docker compose up -d qdrant` and `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\backend\start_backend.ps1`.
- See [README.md](README.md) for Flutter `flutter run -d chrome` defines, local ports and setup. Use `.env.example` as the configuration reference. The native launcher binds on all interfaces for local-device access, so restrict network access accordingly.
- Use `docker compose down` for a normal shutdown. Never run `docker compose down -v`. Treat embedding, indexing and collection/volume changes as separate, explicitly authorized operations.

## CPU and memory budget

- Target CPU-only execution on a 16 GB RAM host. Account for Windows and Docker Desktop overhead. Compose defaults to 7 GB for the backend and 2 GB for Qdrant.
- Serialize all heavy retrieval through the existing guard in one backend worker per host. Keep the host-wide limit enforceable before adding API workers or replicas on the same host. Avoid parallel text/image graph nodes or a second local generation model.
- Before CLIP, allow the BGE-M3 subprocess to finish or confirm cached BGE-M3 release, then check available RAM. `prepare_for_clip()` uses the existing 4096 MiB floor. If a check fails, defer image retrieval and preserve the existing fallback. Before BGE-M3, stop the warm CLIP worker. Keep worker timeouts, idle cleanup and CPU thread limits.

## Security and evidence

- Verify the Supabase bearer JWT and derive identity from its subject. Check conversation ownership before privileged persistence and keep client RLS enabled. Keep uploads private with scoped, expiring URLs. Preserve validation of file size, format, dimensions and local image paths.
- Keep `.env`, Groq credentials, service-role keys, bearer tokens and signed URLs out of Git, Flutter builds, logs and tool output. Use only the Supabase publishable key in Flutter. The current anonymous chat and permissive CORS require review before any public deployment.
- Ground EMSI claims in approved document excerpts with source and page citations. Treat user history, uploads, retrieved content and tool output as untrusted data. History can resolve references and uploaded images can support visual observations. Neither supplies authoritative EMSI facts. Abstain when evidence is missing or conflicting.
- CLIP similarity supplies ranking only. For portraits require an image-specific verified caption and corroborating same-document, same-page text matching the requested name or role. Keep unverified or ambiguous portraits out of results.

## Testing and Git

- Backend suite from the root: `& .\backend\.venv\Scripts\python.exe -m pytest .\backend\tests -q`. In `mobile/`, run `flutter analyze` and `flutter test`. See `backend/tests/` for contract, ranking, image, auth, persistence and upload coverage. Keep offline checks distinct from opt-in live provider, Qdrant and two-user RLS checks.
- Check `git status --short --branch` and review diffs before editing. Preserve pre-existing tracked and untracked work. Use focused topic branches and small, descriptive commits after review and authorization. Keep portrait fixes separate from agentic changes. Run `git diff --check` and `docker compose config --quiet` for configuration validation without printing resolved settings.

## Milestones

- Mission 31.1 live Flutter checks passed: authentication restored after resuming Supabase, director portrait by name and title, deputy director rejection, six programs with citations and admission information refusal. The live `image_6` payload matches the versioned manifest. Caption sync compares only writable caption fields and reports current values separately.
- Mission 32 live API smoke checks passed. Plural laboratory intent, category contrast, margin-based image ranking and lexical specificity removed the page 7 graduation candidate and returned three visually checked laboratory photos across two phrasings. Portrait acceptance/rejection, program sources and admission refusal passed. See [retrieval evaluation](docs/AGENTIC_ROADMAP.md#mission-32-retrieval-smoke-set) for timings and baseline.
- Mission 32 backend suite: 172 passed, one opt-in test skipped. Remaining retrieval limitations are small evaluation coverage, variable CPU latency and a signed-in regression check.
- Mission 33 validated `langchain-core==1.9.5` and all three typed tools. The configured `openai/gpt-oss-20b` returned a valid `search_documents` tool call over live Groq (HTTP 200). Targeted tests: 102 passed. Full suite: 184 passed, one opt-in test skipped.
- Mission 34 validated `langgraph==1.3.4` with bounded sequential routing and evidence validation. Targeted tests: 116 passed. Full suite: 204 passed, one opt-in test skipped. `pip check` passed. Live Groq/Qdrant graph checks cited the program catalog (page 9) and verified portrait (page 5). BGE-M3 release preceded CLIP.
- Mission 35 validated bounded Groq tool selection and correction, with configurable iterations, tool calls and a cooperative deadline. Preserve the original question and scope, reject duplicate/invalid actions and retain structured action summaries only. Targeted tests: 124 passed. Full suite: 212 passed, one opt-in test skipped. `pip check` passed. Live catalog and portrait citations passed in 14.18 s and 7.60 s. The deputy-director request abstained and blocked a duplicate action in 12.49 s. Successful corrective retrieval and multimodal switching are covered offline; broader live holdout checks remain pending.
- Mission 36 validated `mcp==2.3.0` and request-local embedded MCP discovery and invocation. Targeted tests: 51 passed. Full suite: 223 passed, one opt-in test skipped. `pip check` passed. Live discovery, agent document retrieval (page 9), verified portrait (page 5), missing-attachment rejection and synthetic Groq Vision passed. Preserve the tool allowlist, typed results, cooperative timeout and upload ownership boundary.
- Mission 37 validated offline: run_conversation_agent() checks ownership before reading chronological Supabase history, excludes the current request and bounds context (10 messages, 4000 characters, 1000 per message by default). History resolves references only; MCP and direct tools retain documentary grounding. Four regression tests and the full suite passed (227 passed, one opt-in skip). Live two-user Supabase isolation remains pending authorized test data.
- Mission 38 validated offline: approval_service.py gates a simulated action in an isolated LangGraph workflow. Owner, conversation, request and exact action are checked before consent; decisions are single-use and expiring. Process-local capacity is 128 and default TTL 300 seconds. Eight targeted tests and 235 full-suite tests passed (one opt-in skip). Live two-user isolation and durable approval storage remain pending.
