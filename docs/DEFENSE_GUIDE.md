# EMSI-ChatBot — defense and demonstration guide

## 1. Presentation (7–10 minutes)

- **Problem (1 min).** Help students consult the EMSI brochure through grounded text answers, verified images and document/page citations. Explain the difference between retrieved evidence and generated language.
- **Architecture (2 min).** Flutter Web/Android connects to FastAPI and Supabase. Qdrant contains `emsi_text` (BGE-M3) and `emsi_images` (CLIP). Groq generates answers. On a CPU-only 16 GB host, the existing heavy-work lock serializes inference; BGE-M3 must release memory before CLIP and the existing 4096 MiB floor is checked.
- **Classical versus agentic (2 min).** Classical retrieval resolves references, retrieves/ranks documentary passages, generates and validates sources. Agentic LangGraph uses bounded Groq tool selection, LangChain wrappers and embedded read-only MCP; corrective retrieval can reformulate or switch tools when evidence is insufficient. Both reuse the same grounding and model workers. History resolves references without becoming documentary evidence. The previously recorded Groq text model is `openai/gpt-oss-20b`; provider availability and configured model may differ.
- **Security and HITL (1 min).** Supabase PKCE/JWT, owner-scoped persistence, RLS and private attachments; reject unauthorized requests and unsupported evidence. Simulated approval binds exact action, owner/conversation, expiry and one-use decision. No real external action. Structured telemetry reports correlation, stages, latency and errors without private reasoning or raw dialogue. LangSmith and MLflow are optional, disabled by default.
- **Mobile and avatar (1 min).** French STT/TTS, camera, maps, BLE/NFC and the original personalized V6.6 avatar. Demonstrate simulated depth and lip animation honestly: original PNGs and native mesh deformation, not a genuine 3D reconstruction, measured phoneme alignment or proven photorealism.
- **Results and limitations (1 min).** Report the supplied validation totals and historical bounded evaluation, then identify pending live gates.

## 2. Start the supervised demonstration

Before starting, confirm the authorized brochure assets, existing Qdrant collections/volume, active Supabase project and authorized test account. Configure server-only Groq credentials and Supabase service-role key locally in `.env`; Flutter receives only the API URL, Supabase URL and publishable key. Keep Compose loopback bindings and never delete volumes or reindex during the demonstration.

From the repository root in PowerShell, use the existing built images:

```powershell
docker compose up -d
docker compose ps
Invoke-RestMethod http://127.0.0.1:8000/health
```

Open `http://localhost:8080` and sign in. If images must be built from source, use the documented `docker compose up -d --build` separately before the defense. Health confirms the process; Compose readiness checks both collections. Neither proves live provider or authenticated end-to-end behavior.

Alternative native frontend, with the backend already running:

```powershell
Set-Location mobile
$supabaseUrl = Read-Host 'Supabase HTTPS project URL'
$publishableKey = Read-Host 'Supabase publishable client key'
flutter run -d chrome --web-port 5000 `
  --dart-define=API_BASE_URL=http://127.0.0.1:8000 `
  --dart-define="SUPABASE_URL=$supabaseUrl" --dart-define="SUPABASE_PUBLISHABLE_KEY=$publishableKey"
```

For supervised agentic demonstrations set `EMSI_AGENTIC_ENABLED=true` in the local server configuration, then from the repository root run `docker compose up -d --no-build --no-deps backend`. After the demonstration restore `false` and recreate only the backend with the same command. Do not show `.env`, tokens, signed URLs or private data on the projector.

## 3. Demonstration scenarios

| Scenario | Expected evidence or behavior to verify live |
|---|---|
| Classical: « Quelles sont les six filières ? » | Six programs, page 9 citation; inspect the actual result. |
| Director portrait by title/name | Verified portrait and page 5 evidence. |
| Deputy director and admission conditions | Grounded refusal when documentary evidence is absent. |
| Laboratory images | Relevant verified images; prior benchmark matched pages 14, 31, 32. |
| Agentic: repeat program question, « cinquième filière », « son cycle ingénieur » | Observable completed tool summaries, grounded contextual follow-up and citations. Ask explicit Génie Civil duration and inspect page 9. |
| Harmless camera/gallery image | Confirm preview, consent, private authenticated upload and visible-content observations; a logo does not prove institutional affiliation. Refuse unsupported OS identification. |
| Simulated approval | Review proposal, reject, create another and approve once; show status and no external effect. Expiry/replay and ownership checks are separate supervised tests. |
| Voice avatar | French transcription, editable question, actual response playback, stop and fullscreen. Show reduced motion and citations. |
| Campus map | Search/filter verified campuses and open directions only by explicit action; request GPS only with consent. |
| BLE/NFC | Show capability status. If suitable authorized hardware and secure browser are available, select a device, optionally authorize GATT, or read an inert NDEF tag. Never claim a scan result without actual hardware. |

If Groq returns 429, show the actual safe error/fallback and retry controls when appropriate. Do not induce rate limits. If hardware is unavailable, explain the source implementation and defer the live demonstration. Use the [authenticated checklist](AUTHENTICATED_RELEASE_CHECKLIST.md) for two-user isolation, approval replay/expiry and rollback.

## 4. Evidence and remaining limitations

Latest validation reported by the user on 21 December 2026: 261 backend tests passed, one skipped; 117 Flutter tests passed; clean analysis; successful Docker Web build. No commands were rerun for this documentation. The historical [evaluation report](EVALUATION_REPORT.md) records 5/5 cold answer correctness for both modes, Recall@5/nDCG@5 0.667, MRR@10 0.700, two correct refusals and 7/7 relevant returned images. Warm agentic generation encountered Groq 429; the small benchmark does not establish universal performance superiority.

Deferred: signed APK generation and installation, physical Android hardware and USB connectivity, two-user Supabase conversation/storage isolation, broader held-out evaluation, production HTTPS/public deployment review and personalized avatar profiling on actual Web/Android renderers. No measured FPS or exact phoneme synchronization is claimed. Follow [Android release readiness](ANDROID_RELEASE.md) for build, signing and device commands. Keep the approved brochure/processed assets and existing Qdrant data available; the public checkout alone cannot reproduce live retrieval without them.

At the end, restore the rollout flag and stop containers with `docker compose down` only if needed. Preserve all volumes.
