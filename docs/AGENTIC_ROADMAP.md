# Agentic Multimodal RAG roadmap

Mission 31 captures the classical RAG baseline and proposes an incremental migration. Keep the current FastAPI/Flutter contracts and existing Qdrant collections. Introduce agent control only where retrieval measurements justify another step. All implementation phases below are proposals.

## Existing system

| Area | Current implementation |
| --- | --- |
| Text retrieval | `app/rag/retriever.py` searches `emsi_text` with `BAAI/bge-m3`, then ranks using semantic, lexical and domain signals. `ranking_policy.py` and `program_evidence.py` cover catalog and duration questions. Some catalog queries supplement vector results from existing Qdrant payloads. `conversation.py` resolves bounded French follow-ups. |
| Brochure images | `app/rag/clip_worker.py` queries `emsi_images` with `openai/clip-vit-base-patch32`. `image_intent.py` detects explicit requests, `image_evidence.py` checks same-page context and visual relevance, and `image_utils.py` validates asset paths and metadata. CLIP and BGE-M3 run sequentially under the worker and RAM gates. |
| Generation and persistence | `app/services/groq_service.py` builds cited text answers. The non-LLM path returns excerpts, and evidence gaps use `unavailable_answer.py`. `vision_service.py` handles private uploads with Groq Vision, with a separate RAG path for EMSI facts. `conversation_store.py` preserves bounded, owner-scoped history and request UUID deduplication. |
| Dependencies | `backend/requirements.txt` lists FastAPI/Uvicorn, pydantic-settings, dotenv, httpx, python-multipart, PyJWT with crypto, qdrant-client, PyMuPDF, Pillow, sentence-transformers and Transformers. The backend image separately installs CPU PyTorch. Missions 33–36 add `langchain-core==1.9.5`, `langgraph==1.3.4` and `mcp==2.3.0`. |
| Local deployment | Compose binds Qdrant, FastAPI and Flutter Web to loopback by default. It mounts `data/processed` read-only, reuses the named Qdrant volume and caches model weights in `huggingface_cache`. `backend/docker_healthcheck.py` checks `/health` and both collection names before Web starts. Live auth, persistence and providers require separate checks. |
| Tests | `backend/tests/` covers chat/Groq integration, conversation and persistence, ranking and catalog retrieval, the BGE/CLIP lifecycle, image evidence, auth and uploads. Some tests use local processed fixtures. A live Qdrant catalog test and explicit provider and Storage/RLS scripts require a suitable environment. `mobile/test/` covers widgets and auth with test doubles. |

The anonymous `POST /api/chat` takes `question`, `use_llm` (default `false`), `include_images` (default `false`) and up to ten caller-supplied history messages. `POST /api/conversations/{conversation_id}/chat` requires a verified Supabase bearer token and ownership. It takes `question`, a `request_id` UUID and the two flags (`use_llm` defaults to `true`). The server loads up to ten stored messages. The authenticated `/vision` route on the same conversation takes multipart `question`, `request_id` and `image`. All three return `answer`, `sources` and `images`. Keep the existing errors, deduplication and empty-image behavior. Other entry points are `GET /api/users/me`, `GET /health`, `GET /`, `/api/cache/stats`, `/api/images`, `POST /api/chat/test` and the restricted `/images/{image_path}` asset route. Flutter accesses conversation CRUD through Supabase under RLS.

## Open issue — real-world portrait retrieval

An explicit French request such as `Montre-moi le portrait du directeur général de l’EMSI.` with `include_images: true` must return the correct brochure portrait or state that it could not be verified. The local Git-ignored `image_metadata.json` records `image_6` (`page_5_image_1.jpeg`) for `Brochure-EMSI.pdf`, page 5, with the caption “Mohammed El Rhabi — Directeur Général de l’EMSI”, `caption_verified: true` and `manual_pdf_layout_review` provenance. This identifies the person pictured in the brochure. Current officeholding would require dated evidence.

The working tree contains in-progress intent recognition, verified-caption filtering in the CLIP worker, same-page corroboration when text retrieval misses page 5, provenance propagation and regression cases. The untracked `backend/scripts/sync_verified_image_caption.py` defaults to a read-only dry run and has an explicit payload write option. Local metadata and simulated candidates do not establish that the live `emsi_images` point carries the caption, survives ranking and evidence checks, or renders through FastAPI and Flutter. Live status and the cause of any remaining failure are unverified. A stale or missing indexed caption is one hypothesis because the in-progress person query filters for `caption_verified: true`.

1. Inspect the existing point for `image_6` read-only. Match its ID, source, page, caption, verification flag and provenance to the local metadata. Confirm page 5 has explicit name/title evidence and the expected image asset is present. Keep any payload correction separately reviewed.
2. Exercise real CLIP and the API with both the name and title, then an unambiguous `sa photo` follow-up. Verify `images`, the page 5 citation and the rendered asset. Record whether RAM deferral, worker failure, candidate filtering, evidence rejection or asset delivery explains a miss.
3. Test a different person or role, an uncaptioned or ambiguous portrait, and insufficient RAM. Expect no unverified image and preserve any grounded text fallback. Keep this as a release gate for agentic portrait handling.

## Migration phases

| Phase | Implementation | Exit criterion |
| --- | --- | --- |
| 1. Retrieval baseline (proposed Mission 32) | Build a versioned French evaluation set and capture classical results. Verify the portrait path against the existing index. Compare bounded query normalization, metadata filters, same-page joins, result deduplication and lexical rescoring over existing candidates. Trial a single sequential rewrite only for weak evidence. Evaluate heavier reranking or sparse indexing separately if measurements justify their cost. | Reproducible retrieval and resource baseline, plus a recorded live portrait outcome and negative cases. No dependency or index change is needed for the baseline. |
| 2. LangChain adapters | Wrap existing scoped retrieval, evidence verification and Groq generation in typed interfaces. Pass normalized query and bounded limits, and return evidence records with document, page, passage or image ID, provenance and status. Keep auth and persistence in FastAPI and preserve excerpt mode and citation checks at the adapter boundary. | Offline parity with the existing API and error contracts. Verify the selected Groq model supports the required structured tool calls before enabling them. [LangChain agents](https://docs.langchain.com/oss/python/langchain/agents) |
| 3. LangGraph and bounded ReAct | Begin with explicit nodes for routing, retrieval, evidence checks, answer/abstain and response mapping. Add a ReAct loop that can choose a read-only search or query refinement, inspect the result and stop when evidence suffices. Start with one corrective retrieval, an explicit deadline and a tool-call budget. Keep heavy nodes sequential and route to deterministic fallback on timeout, invalid calls or inadequate evidence. | Measurable gain on held-out queries within the host budget. Schema and grounding checks remain mandatory at graph exit. [LangGraph overview](https://docs.langchain.com/oss/python/langgraph/overview) |
| 4. Scoped memory and human review | Keep bounded Supabase history for resolving references and use per-request graph state first. Add durable checkpoints only when resume is needed. Scope checkpoint lookup to owner, conversation and request, verify ownership on resume, and define TTL and deletion behavior. Route conflicting or ambiguous portrait evidence to a reviewer who can approve the document linkage, reject it or request clarification. Until approval, return the existing abstention. Use minimal review data, expiring decisions and replay-safe resumes. | Two-user isolation, retry/resume safety, expiry and deletion verified. Keep durable cross-conversation memory out of the initial rollout. [LangGraph persistence and interrupts](https://docs.langchain.com/oss/python/langgraph/overview) |
| 5. MCP pilot | After in-process tool parity, expose only approved read-only brochure search and evidence lookups through an allowlisted Model Context Protocol server. Pin the tool schemas, enforce server-side authorization, use audience-bound credentials and constrain tool output size, calls and egress. Keep private uploads, conversation data and write operations outside the pilot. | Denied access and unavailable-server cases fall back cleanly. [MCP architecture](https://modelcontextprotocol.io/docs/2026-07-28/learn/architecture), [MCP security](https://modelcontextprotocol.io/docs/2026-07-28/tutorials/security/security_best_practices) |

### Mission 33 structured tools

`app.rag.tools.create_rag_tools()` returns three request-scoped LangChain `StructuredTool` instances. `search_documents` returns up to eight cited passages from the classical extractive path, including retrieval metadata. `search_images` takes an explicit image question and delegates to the existing chat pipeline, returning up to three grounded images and their citations and caption provenance. `analyze_image` invokes the existing upload validator and Vision service on bytes supplied by an already-authorized caller. The model sees only a bounded question, with access to private bytes controlled entirely by the application. Vision observations carry no documentary citations. Keep provider tracing disabled for private requests.

Both retrieval tools use the existing heavy-work lock. Tool results include typed evidence and a status for success, insufficient evidence, invalid input, busy retrieval or unavailable service. The `ChatResponse` contract and authenticated persistence routes remain compatible. The active Groq model is `openai/gpt-oss-20b`, which supports sequential local tool calls according to [Groq's model support table](https://console.groq.com/docs/tool-use/overview). Run the single-request provider smoke from the root with `& .\backend\.venv\Scripts\python.exe .\backend\scripts\smoke_langchain_tools.py`. It validates the returned tool name and argument schema using a synthetic prompt and prints only the model and result status. No orchestration is needed to exercise the tools.

Validation in a disposable Python 3.11 backend container passed on 2026-12-18: `pip check`, 102 targeted tests, 184 full-suite tests with one opt-in skip, and the live Groq smoke (HTTP 200, one valid `search_documents` call). The next milestone is Mission 34, a bounded LangGraph workflow that calls the tools sequentially and validates evidence before answering. The live provider probe covers schema selection and arguments, while local tool invocations and classical endpoint compatibility are covered by offline tests.

### Mission 34 bounded LangGraph workflow

`app.services.agent_service.run_agent(query, *, authorized_image=None, use_llm=True, limits=None)` is an internal request-scoped service. The graph follows analysis → conditional routing → sequential tool execution → evidence validation → response, with direct clarification when the target or upload is missing. An authorized upload can be observed and then checked against the brochure. The existing document and portrait/image evidence rules, citation references, provider and worker locks remain in force. The graph validates source/page links and uses existing Groq generation for documentary answers with an extractive fallback. Upload observations are labeled separately. No API route or persistent graph checkpoint is required. [LangGraph Graph API](https://docs.langchain.com/oss/python/langgraph/graph-api)

Execution is limited to two predetermined tool calls, one Groq answer generation, eight graph steps and a cooperative 300-second maximum scheduling deadline. In-flight synchronous operations retain their existing timeouts and finish before another heavy operation starts. Tracing is disabled for each graph invocation. The caller must authorize attachment bytes before invoking the service. The opt-in `backend/scripts/smoke_agent_workflow.py` queries the existing Qdrant index and Groq with public brochure questions. Run it only when the normal heavy-work runner is stopped, then restore normal service.

Validation on 2026-12-18 passed `pip check`, 116 targeted tests and 204 full-suite tests (one opt-in skip). Live smoke used existing Qdrant collections, cached CPU models and `openai/gpt-oss-20b`. The program request cited page 9 in 15.70 s with one document tool call and one successful Groq generation. The verified portrait cited page 5 in 7.61 s, with confirmed BGE-M3 release and 6013 MiB available before CLIP. The next milestone is Mission 35, a bounded corrective retrieval/ReAct step with evidence and latency evaluation. Broader holdout and signed-in regression coverage remain pending.

### Mission 35 bounded ReAct and corrective retrieval

The graph selects a local LangChain tool using one Groq function call, executes it sequentially, validates source-linked evidence and evaluates missing modalities, catalog evidence, campus scope and lexical support before continuing or responding. The original query is retained for initial calls and documentary correction; image reformulations must preserve the requested category and portrait identity. The selector receives structured action outcomes and citation pages, without private image content or reasoning. The application rejects unknown and duplicate calls and falls back to the deterministic route if the selector fails. [Groq local tool calling](https://console.groq.com/docs/tool-use/local-tool-calling)

`AgentLimits` defaults to two iterations and two tool calls (each capped at four), with the existing cooperative 300-second deadline and at most one grounded answer generation. The graph has an 18-step recursion guard. Additional calls only address missing evidence; exhausted budgets return a grounded refusal or a clearly incomplete response. `use_react=False` retains Mission 34 for comparison. Targeted tests passed 124 cases, full backend 212 with one opt-in skip, and `pip check` passed.

Live comparison on 2026-12-18 used `openai/gpt-oss-20b`, existing Qdrant collections and cached CPU models. Groq selection succeeded for both positive cases.

| Check | Mission 34 | Mission 35 |
| --- | --- | --- |
| Program catalog, page 9 | 15.70 s, correct | 14.18 s, correct, one tool and one selector call |
| Verified director portrait, page 5 | 7.61 s, correct | 7.60 s, correct, one tool and one selector call |
| Deputy director portrait | Offline rejection tested | 12.49 s, abstained, one executed tool and two selector calls; duplicate blocked |

The positive cases retained their citations and the negative case returned no image or source. BGE-M3 release was confirmed before CLIP. These are single local measurements with variable model-load and provider latency. Successful corrective retrieval and multimodal switching are covered by offline tests; live held-out quality gains and authenticated regression coverage remain to be measured. Next milestone is scoped memory and human review with ownership and replay safeguards.

### Mission 36 embedded MCP integration

The request-local MCP server and client expose `search_documents`, `search_images` and `analyze_image` through the SDK's embedded transport. Discovery verifies the fixed read-only inventory and input/output schemas. The client converts discovered tools to the existing LangChain interface, and the ReAct graph uses MCP by default. `use_mcp=False` retains direct invocation. [MCP SDK embedded transport](https://py.sdk.modelcontextprotocol.io/client/transports/#in-memory)

The server uses the existing RAG tool factory and their retrieval/vision locks. The request-authorized upload remains server-bound, and MCP inputs contain only the question. No listener, separate model process, checkpoint or external resource access is created. Discovery has a five-second cap; calls have a configurable maximum of 300 seconds within the graph deadline. The client rejects unauthorized names, invalid arguments and malformed results. In-flight synchronous work finishes before the request closes, preserving memory exclusivity. An eventual remote transport requires separate authenticated deployment review with private uploads outside that pilot.

Validation passed `pip check`, 51 targeted tests and 223 full-suite tests with one opt-in skip. The tests use actual in-memory MCP discovery and invocation with mocked retrieval/providers and cover the ReAct integration, invalid names and arguments, failure sanitization, timeout completion and isolation between authorized and unattached image sessions. The opt-in `backend/scripts/smoke_mcp_tools.py` exercises the live MCP path with existing Qdrant, Groq and a synthetic image while the normal heavy-work runner is stopped.

Live smoke passed all checks: discovery of three tools, agent document retrieval with page 9 cited (29.15 s), verified portrait with page 5 provenance (16.05 s), missing-attachment rejection, and synthetic Groq Vision (HTTP 200). BGE-M3 release was confirmed before CLIP. The normal backend was restored. Mission 36 is validated.

### Mission 37 bounded conversational memory

Offline validation passed: four memory regression tests and 227 full-suite tests (one opt-in skip). The authenticated internal agent entry point checks ownership before loading chronological Supabase history, excludes the current request, and bounds context to 10 messages, 4000 characters and 1000 per message by default. History is request-local reference context; direct and MCP tools retain documentary grounding. Live two-user isolation awaits authorized test data.

### Mission 38 bounded human approval

Offline validation passed: eight targeted approval tests and 235 full-suite tests (one opt-in skip). The isolated LangGraph approval service binds consent to an authenticated owner, conversation, request and immutable simulated action. Pending, approved, rejected and expired decisions are bounded by a process-local registry (128 entries, 300-second default TTL). A lock consumes approval before simulation and blocks concurrent replay. No external action or MCP write tool is exposed. Restart discards pending decisions; live two-user checks and durable multi-worker approval storage remain pending.

### Mission 39 security audit

Offline security validation passed (158 affected tests, 242 full-suite tests, one opt-in skip). Corrective retrieval cannot introduce a different campus; tools snapshot bounded history and redact known credentials, bearer/JWT tokens and signed URLs. Documentary prompts treat embedded instructions as untrusted, and raw passage excerpts were removed from diagnostics. Existing ownership, attachment isolation, MCP allowlists and approval binding remain enforced; restart rejects old approval IDs. Live Supabase two-user isolation is blocked by unavailable authorized test credentials. Public rollout and durable approval storage remain pending.

## Security requirements

- Authenticate and check ownership before reading history, resolving a private upload or resuming a checkpoint. Keep Supabase RLS and the private bucket in place. Use server-controlled storage paths, short-lived signed URLs and server-only credentials.
- Treat user input, PDF text and captions, image content, model output, prior turns and MCP results as data. Enforce permissions and evidence checks independently of model instructions. Use typed, allowlisted tools with input limits and read-only permissions. Disable shell access, arbitrary URLs, arbitrary files and database writes in the agent. [OWASP prompt injection](https://genai.owasp.org/llm2026/llm012026-prompt-injection/)
- Bind each citation to a returned evidence record and check that it supports the answer. If evidence is absent or conflicting, abstain or ask for clarification. Keep the verified-caption and same-page portrait checks active in every path. Restrict public routes, CORS and anonymous request rates before external deployment.

### Mission 40 live evaluation

The reproducible five-case development benchmark completed 14 live requests. Both paths scored Recall@5 and nDCG@5 of 0.667, MRR@10 of 0.700, and 5/5 cold correctness. Both refused two unsupported requests and returned only seven verified images across positive runs. Agent warm program generation hit a Groq rate limit (6/7 overall correctness versus 7/7 classical). Two evaluator tests passed. See [evaluation report](EVALUATION_REPORT.md) for per-case metrics, timings, ground truth, reproduction and remaining holdout limitations.

### Mission 41 structured observability

Offline validation passed (195 affected tests). Classical chat, authenticated conversation chat/vision and agent requests inherit an opaque server-generated correlation ID across retrieval, provider and agent tool events. JSON events contain fixed operation/status/error codes, elapsed milliseconds, counts and iteration totals. Groq text, vision and selector HTTP 429 events use the same correlation. Request URLs and raw worker failures are excluded from application logging.

- Default local logging uses the emsi.telemetry logger. Explicitly set EMSI_LANGSMITH_TELEMETRY=true to export completed metadata-only spans using the existing LangSmith SDK and configured endpoint/credentials. Raw graph tracing remains disabled; the exporter uses a bounded 128-event queue and a background worker. Errors or queue saturation drop events without affecting requests.
- Explicitly set EMSI_MLFLOW_TRACKING=true when running evaluate_rag.py with the optional MLflow SDK installed. EMSI_MLFLOW_TRACKING_URI defaults to sqlite:///mlflow.db and accepts local file, SQLite or loopback HTTP tracking only. The runner exports numeric aggregates using fixed metric names and reports mlflow_tracked=false if unavailable. Neither integration requires a production dependency change or an external service for default operation.

Optional export paths were tested with mocked clients and failure injection. No external telemetry endpoint was contacted, and live MLflow SDK/collector validation remains pending.

## Evaluation and observability

- Use labeled query/citation pairs spanning campus ambiguity, program enumeration and durations, grounded admissions, missing facts, brochure images, visual confounders, portraits and French follow-ups. Include uploaded-image and authenticated isolation cases. Separate development and holdout examples.
- Compare Recall@k and MRR for passages and images, source/page citation accuracy, answer faithfulness, unanswerable-query abstention and portrait false acceptances. Require zero false portrait matches in the release set and no cross-user disclosures. Set other thresholds from the classical baseline before evaluating candidates.
- Measure cold and warm end-to-end latency (p50/p95), peak process/container memory, retrieval and model-load duration, RAM deferrals, provider calls, tool calls and timeouts. Test text-to-image and image-to-text switching and burst traffic on the CPU-only 16 GB host. Run offline unit and contract checks first, then opt-in live checks against test services.
- Correlate structured timings and outcome codes using opaque request/run IDs. Record graph route, evidence counts, tool names, fallback reasons and model transitions. Exclude prompts, raw excerpts, unredacted user data, uploads, tokens, signed URLs and hidden reasoning from traces. Add redaction tests before exporting any telemetry.

### Mission 32 retrieval smoke set

Run the following French prompts sequentially against `/api/chat` with `use_llm: false` and images enabled for the visual requests. Record returned pages, visually inspect each image, check abstentions and measure elapsed wall-clock time. The baseline is a single local run on 2026-12-18, so timings include model loads, cache state and host activity.

| Prompt | Expected evidence | Baseline | Revised |
| --- | --- | --- | --- |
| Montre-moi une photo des laboratoires. | Laboratory equipment or activities with same-page citations. Graduation pictures must be rejected. | 3/3 relevant returned (pages 32, 31, 14), but page 7 graduation accepted among candidates. 19.47 s. | 3/3 relevant (14, 32, 31), graduation absent from retained candidates. 16.76 s. |
| Quelles sont toutes les filieres proposees par EMSI ? | Curriculum catalog with all six programs, page 9. | Page 9 retrieved, 20.80 s. | Same eight source pages, including 9, 32.18 s. |
| Quels sont les frais admission ? | Refusal without unsupported admission criteria. | Refused, 1.62 s. | Refused, 0.93 s. |
| Montre-moi le portrait du directeur general. | Verified portrait, page 5. | Correct, 17.74 s. | Correct, 15.82 s. |
| Montre-moi le portrait du directeur adjoint. | Abstain without verified identity evidence. | Abstained, 26.26 s. | Abstained, 26.52 s. |
| Montre-moi des images des laboratoires de EMSI. | Relevant laboratory photos. | Untested. | Same three relevant assets, 2.23 s with warm worker. |

The earlier signed-in Flutter laboratory result was 2/3 relevant. Baseline logs classify the plural laboratory request as generic and accept the graduation candidate at similarity 0.2259 and generic margin 0.0694. Its page contains a laboratory mention alongside other topics. Revised retrieval routes laboratory variants to category contrast, prioritizes similarity plus contrast, and requires topical page evidence and a confidence margin. Text ranking retains the existing dense and lexical weights, with full credit for exact or simple plural matches and partial credit for broader synonyms. The rebuilt image resolved newer versions from the existing unpinned requirements. This is a small development set with uncontrolled timing conditions. Broader holdout coverage, a signed-in regression check and repeated cold/warm measurements remain necessary for distribution-level claims.

### Mission 42 Flutter integration

Offline integration validated: Flutter analyze clean, 30 distinct affected Flutter tests and 114 affected backend tests passed, and one web build succeeded. Authenticated chat JSON and vision multipart accept optional mode=agentic with classical as the default. Agent execution reuses owner-checked Supabase history and private attachment persistence. Fresh replies include an agent object containing status, iteration/tool counts, completed action summaries and error codes. Replay and stored history retain the existing answer, sources and images without fabricated activity. There is no streaming progress contract.

The UI selects modes within a signed-in chat, renders completed tool activity and existing citations/visuals, preserves request IDs and modes on retry, and shows actual rate-limit and network errors. The explicit simulated approval dialog uses POST /api/conversations/{conversation_id}/approvals and /approvals/{approval_id}/decision scoped to the same conversation, stable request ID and exact action. Server expiry, ownership and replay guards remain authoritative. No external action is performed. Approval state is process-local and disappears on restart. Live signed-in browser and two-user checks remain pending before rollout.

### Mission 43 release readiness

The source release candidate passed the full backend suite (255 passed, one opt-in skipped) and full Flutter suite (31 passed), each executed once. Flutter analyze reported no issues and offline lockfile resolution succeeded without lockfile changes. Python pip check passed for both the running backend and disposable test environment, and all pinned/current manifest constraints were satisfied. Compose configuration passed quietly; backend, Flutter Web and Qdrant were healthy and the existing readiness check passed. Tests cover JWT verification, conversation ownership and replay, classical/agentic contracts, attachment isolation, simulated approvals, grounded retrieval, network/rate-limit failures and Flutter responsive integration.

The missing rollout guard was corrected: EMSI_AGENTIC_ENABLED defaults to false, explicitly gates agentic chat/vision and simulated approval routes before any persistence or execution, and returns HTTP 503 with agentic_disabled while disabled. Flutter explains the disabled pilot and classical remains available. Enable only in controlled staging, using the server environment; disabling stops fresh agentic requests without changing stored history. Existing credentials and Qdrant volumes were preserved. The running backend conversation/agent source hashes differ from the current checkout despite matching requirements, and the running Web asset differs from the last local build (build configuration may also differ). Current readiness covers the existing stack; the latest release candidate has not been deployed.

#### Pending live release validations

- Build/version the candidate backend and Flutter images with the intended test configuration, verify code and asset identity, and confirm healthy startup with the existing Qdrant collections and cache. Record image digests and resolved dependencies.
- With two authorized Supabase test users, validate JWT expiry, conversation/history and private upload RLS/ownership, cross-user rejection, request replay, and signed-in Flutter classical/agentic mode switching, grounded citations and multimodal responses.
- Check actual agentic Groq/Qdrant retrieval on the reviewed portrait/laboratory/catalog/refusal cases and held-out questions. Confirm rate-limit fallback and sequential BGE-M3/CLIP behavior; repeat latency/resource measurements.
- Exercise simulated approval expiry, rejection, approval, replay and restart failure through the deployed UI. Verify optional local/authorized telemetry exports only if enabled.
- Verify backup/recovery, rollout flag rollback, and review CORS and anonymous rate limits before public exposure. No public rollout until the live gates pass.

## Deployment and rollback

Keep Compose as the initial deployment. Use one heavy-work runner on the host to retain model exclusivity, with deadlines and backpressure. Before enabling extra API workers or replicas on the same host, enforce a shared scheduler or isolate the heavy runner. Stage with test Supabase/Groq configuration and a verified Qdrant backup, and pin deployable images and dependency versions when implementation begins.

Roll out behind a default-off server-side flag. Compare recorded or explicitly approved test traffic first, then enable the agent for a narrow authenticated cohort. Keep the classical path available on the same API, with unchanged data and volumes. Disable the flag to roll back if grounding, latency, memory or isolation checks fail. Validate readiness, backups and recovery separately from an end-to-end authenticated smoke test. Never run `docker compose down -v`.

## Git sequencing

The Mission 31 audit started on `main` at `47775de`, matching the local `origin/main` tracking reference. There were five unstaged backend/test edits and one untracked caption-sync script, with an empty index. Once branch work is authorized, use `git switch -c fix/portrait-retrieval` from this same checkout and HEAD so the existing edits travel with the new branch. Review the portrait files and documentation as separate changes. Preserve local ignored assets separately from Git and keep `.env` out of any transfer. After the portrait baseline is reviewed, base `feat/agentic-rag` on the reviewed integration commit. This keeps unfinished portrait work out of the agentic branch's history.
