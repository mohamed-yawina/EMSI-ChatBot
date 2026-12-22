# EMSI ChatBot

**A document-grounded, multimodal AI assistant for the École Marocaine des Sciences de l'Ingénieur (EMSI).**

Classical RAG · Agentic RAG · Multimodal Search · Personal Voice Avatar · Web & Android

[![Academic release](https://img.shields.io/badge/Academic%20Release-v1.0.0-146548)](https://github.com/mohamed-yawina/EMSI-ChatBot/tree/v1.0.0)
![Flutter](https://img.shields.io/badge/Flutter-Dart-02569B?logo=flutter&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-Python-009688?logo=fastapi&logoColor=white)
![LangGraph](https://img.shields.io/badge/Agentic%20AI-LangGraph-176B55)
![Qdrant](https://img.shields.io/badge/Vector%20DB-Qdrant-DC244C)
![Supabase](https://img.shields.io/badge/Supabase-Auth%20%26%20Storage-3ECF8E?logo=supabase&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)

[Overview](#overview) · [Features](#features) · [Architecture](#architecture) · [Getting started](#getting-started) · [Evaluation](#evaluation) · [Documentation](#documentation)

---

## Overview

**EMSI ChatBot** is an academic software engineering project designed to help students and prospective students explore the EMSI brochure through natural-language conversations. Instead of relying only on a language model's general knowledge, the assistant retrieves document evidence and returns answers with source and page references.

The project combines a classical and an agentic Retrieval-Augmented Generation (RAG) pipeline with text and image retrieval, authenticated conversations, multimodal image questions, French voice interaction and a personalized animated avatar. A Flutter application provides a responsive interface for Web and Android.

### Project highlights

| Capability | Implementation |
| --- | --- |
| Document-grounded Q&A | BGE-M3 embeddings, semantic/lexical ranking, Qdrant and Groq |
| Multimodal retrieval | CLIP-based search over indexed brochure images |
| Agentic orchestration | LangGraph, bounded ReAct, LangChain tools and embedded MCP |
| Personalized experience | Supabase authentication, conversation history and dashboard |
| Voice and avatar | French STT/TTS, approximate lip synchronization and 2.5D rendering |
| Quality assurance | 378 successful automated tests reported for the academic release |

## Features

### Intelligent assistant

- **Classical RAG:** retrieve and rank brochure passages, generate a contextual answer and validate PDF citations against document metadata.
- **Agentic RAG:** select among allowlisted retrieval and vision tools, perform bounded corrective retrieval and abstain or ask for clarification when evidence is inadequate.
- **Multimodal search:** retrieve relevant brochure images with CLIP when explicitly requested; image retrieval is disabled by default.
- **Vision:** ask questions about an authenticated private camera or gallery attachment, with visual observations distinguished from document evidence.
- **Conversational memory:** resolve follow-up questions using bounded context. Authenticated history is scoped to the selected conversation; previous generated answers are not documentary evidence.
- **Human-in-the-loop:** propose simulated actions for explicit review, accept or reject decisions, and enforce ownership, expiration and one-use approval. No real sensitive external action is exposed.

### Web and mobile experience

- Responsive Material 3 interface, light/dark themes, conversation search, favorites, archive and personal dashboard.
- Account registration, email confirmation, sign-in, password recovery and session restoration through Supabase.
- Live camera capture and gallery selection as separate actions.
- French speech recognition, voice synthesis, playback interruption and optional continuous conversation.
- Interactive campus map with **18 documented campus locations**, GPS consent, distance sorting and external directions.
- Bluetooth Low Energy discovery and read-only NFC/NDEF, subject to hardware, permissions and browser support.

### Personalized voice avatar (V6.6)

The avatar uses eight personalized transparent PNG portraits, landmark-aligned expression blending, calibrated approximate depth, native textured-mesh deformation, lighting, blinking, breathing and head/shoulder motion. Its mouth movement uses spelling-derived French viseme approximations synchronized to available TTS playback and word-boundary events.

The result is an interactive **2.5D portrait renderer**, not a reconstructed 3D human model. Exact phoneme alignment, photorealism and measured rendering performance are not claimed.

## Architecture

```mermaid
flowchart TD
    U["User"] --> F["Flutter Web / Android"]
    F -->|"REST API / Bearer JWT"| API["FastAPI"]
    F <-->|"Auth and conversation CRUD (RLS)"| S["Supabase Auth / PostgreSQL / Private Storage"]
    API -->|"Verify JWT / owner-scoped persistence"| S
    API --> MODE{"Retrieval mode"}
    MODE --> C["Classical RAG"]
    MODE --> A["Bounded LangGraph Agent"]
    A --> T["LangChain tools / embedded MCP"]
    T --> R["Document and image retrieval"]
    C --> R
    R --> B["BGE-M3 - Text embeddings"]
    R --> CL["CLIP - Image embeddings"]
    B --> QT[("Qdrant: emsi_text")]
    CL --> QI[("Qdrant: emsi_images")]
    R --> E["Selected evidence and citation validation"]
    E --> G["Groq LLM"]
    A <-->|"Bounded tool selection"| G
    A -.-> H["Simulated approval workflow"]
    G --> API
    API --> F
    API -->|"Private image question"| V["Groq Vision"]
    V --> API
```

### Request lifecycle

1. The client sends a question and optional context or an authorized image attachment.
2. FastAPI validates the request and, for protected routes, verifies the Supabase JWT and conversation ownership.
3. The classical pipeline retrieves evidence directly; the agentic pipeline can invoke bounded tools to refine the search.
4. BGE-M3 retrieves text candidates; optional CLIP retrieval finds brochure images. Heavy CPU model work is serialized to control memory usage.
5. When LLM generation is enabled, Groq receives the question and selected evidence. Returned citations are validated using Qdrant source/page metadata.
6. The response is displayed in Flutter and optionally synthesized as speech. Authenticated exchanges are persisted in the selected conversation.

### Agentic workflow

```mermaid
flowchart LR
    Q["Question and bounded history"] --> S["Select tool"]
    S --> X["Execute authorized tool"]
    X --> V{"Validate evidence"}
    V -->|"Sufficient"| R["Grounded response"]
    V -->|"Correction within budget"| S
    V -->|"Insufficient / limit reached"| F["Clarification or safe refusal"]
```

Agentic execution is disabled by default on the server. Its controlled rollout is documented in the [agentic roadmap](docs/AGENTIC_ROADMAP.md). The agent has finite iteration, tool and time budgets; simulated approvals are handled separately.

## Technology stack

| Layer | Technologies |
| --- | --- |
| Frontend | Flutter, Dart, Material 3 |
| Backend | Python, FastAPI, Uvicorn, Pydantic |
| Text embeddings | BGE-M3, Sentence Transformers |
| Visual embeddings | CLIP, Transformers |
| Vector database | Qdrant |
| LLM and Vision | Groq Cloud, configurable text and vision models |
| Agentic AI | LangChain Core, LangGraph, bounded ReAct, embedded MCP |
| Authentication and persistence | Supabase Auth, PostgreSQL, Row Level Security, private Storage |
| Voice | speech_to_text, flutter_tts, Web Speech API |
| Mobile integrations | camera, image_picker, flutter_map, geolocator, Flutter Blue Plus, nfc_manager |
| Observability | Structured logs; optional LangSmith / MLflow integrations (off by default) |
| Infrastructure | Docker Compose, Nginx |

## Repository structure

```text
EMSI-ChatBot/
├── backend/
│   ├── app/
│   │   ├── api/           # Authenticated API routes
│   │   ├── rag/           # Retrieval, ranking, memory and evidence
│   │   ├── security/      # JWT verification and secret redaction
│   │   ├── services/      # Agent, Groq, MCP, approvals and persistence
│   │   └── main.py        # FastAPI entry point and classical RAG
│   ├── scripts/           # Extraction, embeddings, indexing, evaluation
│   ├── tests/             # Automated backend regressions
│   └── requirements.txt
├── mobile/
│   ├── lib/
│   │   ├── auth/          # Authentication flow
│   │   ├── models/        # Dart data models
│   │   ├── screens/       # Chat, voice, camera, mapping and connectivity
│   │   ├── services/      # API, voice, images and Supabase integration
│   │   ├── widgets/       # Avatar rendering and reusable UI
│   │   ├── theme/
│   │   └── main.dart
│   ├── assets/avatar/     # Personalized portrait assets
│   ├── android/
│   ├── test/              # Flutter regressions
│   └── Dockerfile
├── supabase/migrations/   # SQL schema and storage/RLS policies
├── data/                 # Instructions for local corpus preparation
├── docs/                 # Architecture-related notes, evaluation and guides
├── .env.example
├── Dockerfile.backend
└── docker-compose.yml
```

## Getting started

### Prerequisites

- Git and Docker Desktop with Docker Compose v2.
- An authorized copy of the EMSI brochure, matching processed assets and provisioned Qdrant collections.
- Network access for Groq and the first download of model weights.
- A Groq API key and available model identifiers; a configured Supabase project for authenticated functionality.
- Adequate RAM for CPU model inference. The documented development environment used a 16 GB host; available memory and Docker limits affect retrieval availability.
- For native development: Python 3.11 and a compatible Flutter SDK. Android Studio and a device/emulator are needed for Android builds.

> [!IMPORTANT]
> The repository intentionally excludes the source PDF, generated corpus assets, Qdrant data, credentials and private uploads. The normal startup path does **not** create or reindex Qdrant collections. A fresh clone requires separately provisioned runtime data. See [corpus setup](data/README.md) and the [Windows installation guide](docs/INSTALLATION_WINDOWS.md).

### 1. Clone the academic release

```powershell
git clone https://github.com/mohamed-yawina/EMSI-ChatBot.git
cd EMSI-ChatBot
git checkout v1.0.0
```

To work on a development branch instead, check out the intended branch before editing.

### 2. Configure the corpus and services

Place an authorized brochure at `data/documents/Brochure-EMSI.pdf`. Provide the matching generated data under `data/processed/` and the pre-existing Qdrant collections:

| Collection | Purpose |
| --- | --- |
| `emsi_text` | BGE-M3 document embeddings |
| `emsi_images` | CLIP image embeddings |

The existing Windows development database reported **118 text points** and **147 image points**. These are historical local collection counts, not assets bundled with the release.

Use the documented data-preparation scripts only when intentionally provisioning or refreshing your corpus. Confirm the correct existing Qdrant volume before startup; do not overwrite or recreate it as a troubleshooting shortcut.

For authentication and private conversations, configure Supabase Auth (email confirmation, allowed callback URLs and asymmetric JWT signing keys), and review and apply the migrations in order:

1. [Conversation and message schema](supabase/migrations/20261118_mission20_conversations.sql)
2. [Private image uploads](supabase/migrations/20261119_mission21_private_chat_uploads.sql)

See [Supabase setup](docs/MISSION20_SUPABASE_SETUP.md) and [Vision setup](docs/MISSION21_VISION_SETUP.md). These migrations are not applied automatically.

### 3. Configure environment variables

Create a local environment file without overwriting an existing one:

```powershell
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
```

| Variable | Purpose |
| --- | --- |
| `GROQ_API_KEY` | Server-only Groq credential |
| `GROQ_MODEL` | Available text generation model |
| `GROQ_VISION_MODEL` | Available Vision model |
| `SUPABASE_URL` | Supabase project URL |
| `SUPABASE_PUBLISHABLE_KEY` | Public client configuration |
| `SUPABASE_SERVICE_ROLE_KEY` | Server-only privileged persistence credential |
| `EMSI_AGENTIC_ENABLED` | Server feature flag; defaults to `false` |
| `FLUTTER_API_BASE_URL` | Browser-reachable FastAPI URL |
| `QDRANT_VOLUME_NAME` | Name of existing Qdrant storage volume |

Use `.env.example` for the full list of supported configuration variables. Never commit `.env`, provider keys, signing keys or private data. The Groq key and Supabase service-role key must never be included in Flutter.

### 4. Start the Docker stack

From the repository root, once the data and configuration are ready:

```powershell
docker compose config --quiet
docker compose up -d --build
docker compose ps
Invoke-RestMethod http://127.0.0.1:8000/health
Invoke-RestMethod http://127.0.0.1:6333/collections
```

| Service | Default local address |
| --- | --- |
| Flutter Web | http://localhost:8080 |
| FastAPI / Swagger | http://localhost:8000/docs |
| Backend process health | http://localhost:8000/health |
| Qdrant | http://localhost:6333 |

The Compose readiness check verifies the API and expected Qdrant collections; this does not prove Groq or Supabase connectivity. If port 8080 is occupied by another project, resolve the collision before starting Flutter Web.

To stop the stack while retaining the named volumes:

```powershell
docker compose down
```

**Do not run `docker compose down -v` for normal shutdown.** Keep your original Qdrant volume and separate verified backups of local data.

### Native development and Android

Use the [Windows guide](docs/INSTALLATION_WINDOWS.md) for the Python virtual environment and Flutter development commands. The [Android release guide](docs/ANDROID_RELEASE.md) documents emulator/USB connectivity, HTTPS requirements, signing and APK generation. A final signed APK and physical-device validation remain deferred.

## API reference

The live OpenAPI specification is available at `/docs` when FastAPI is running.

| Method | Route | Access / purpose |
| --- | --- | --- |
| GET | `/health` | Process health |
| POST | `/api/chat` | Anonymous compatibility route |
| POST | `/api/chat/test` | Lightweight API contract check |
| GET | `/api/images` | Indexed brochure image metadata |
| GET | `/api/cache/stats` | In-process cache statistics |
| GET | `/api/users/me` | Authenticated identity |
| POST | `/api/conversations/{conversation_id}/chat` | Authenticated persistent chat |
| POST | `/api/conversations/{conversation_id}/vision` | Authenticated image question (multipart) |
| POST | `/api/conversations/{conversation_id}/approvals` | Propose a simulated action |
| POST | `/api/conversations/{conversation_id}/approvals/{approval_id}/decision` | Approve or reject a simulated action |

Example classical chat request:

```json
{
  "question": "Quelles sont les filières proposées par l'EMSI ?",
  "use_llm": true,
  "include_images": false,
  "history": []
}
```

Responses include an answer, a list of document/page sources and a list of matching images when available. Unsupported factual claims may result in clarification or refusal. Protected chat and vision routes use verified bearer tokens, not client-supplied identity.

## Evaluation

### Automated validation

The final user-reported validation on **21 December 2026** was:

| Check | Result |
| --- | ---: |
| Backend pytest suite | 261 passed, 1 skipped |
| Flutter tests | 117 passed |
| **Total passed** | **378** |
| Flutter static analysis | No issues found |
| Docker Web build | Successful |

These are recorded validation results, not a live CI badge or a new rerun. The automated backend suite uses mocks for external providers and model work.

To run checks locally from the repository root, after installing the backend dependencies in `backend/.venv`:

```powershell
& .\backend\.venv\Scripts\python.exe -m pip install pytest
& .\backend\.venv\Scripts\python.exe -m pytest .\backend\tests -q

Set-Location mobile
flutter pub get
flutter analyze
flutter test
```

### Classical versus agentic RAG

A limited live development benchmark on **18 December 2026** compared 5 cold cases per mode plus warm repeats (14 requests total).

| Metric | Classical RAG | Agentic RAG |
| --- | ---: | ---: |
| Cold Recall@5 | 0.667 | 0.667 |
| Cold nDCG@5 | 0.667 | 0.667 |
| Cold MRR@10 | 0.700 | 0.700 |
| Cold answer correctness | 5/5 | 5/5 |
| All-run answer correctness | 7/7 | 6/7 |
| Correct refusals | 2/2 | 2/2 |
| Relevant returned images | 7/7 | 7/7 |

The warm agentic program repeat encountered a provider HTTP 429. The sample is small and development-oriented; it does not establish a universal accuracy or latency advantage. See the full [evaluation report](docs/EVALUATION_REPORT.md) for methodology, source labels, citation accuracy, timings and limitations.

## Security and responsible AI

- JWT signatures and claims are validated against Supabase JWKS for protected API routes.
- Conversation persistence is owner-scoped; database policies use RLS and uploads use private Storage.
- Documentary citations are validated against retrieved source/page metadata rather than fabricated passage identifiers.
- Agent tools are allowlisted and bounded. Simulated approvals are tied to the authenticated owner, conversation and proposed action.
- GPS, camera and device features require platform capability and explicit user action. NFC is read-only.
- Structured telemetry avoids secrets, raw dialogue and private reasoning. Provider calls may transmit relevant document excerpts, bounded conversation context and authorized uploaded images.
- Default Compose ports are bound locally. Anonymous compatibility routes and permissive CORS require review before any shared/public deployment.

The application is a supervised academic prototype, not a certified production service. The live two-user isolation checks, physical-device BLE/NFC and signed APK, broader held-out RAG evaluation, avatar profiling and production deployment review remain pending. Automated checks do not substitute for those validations.

## Documentation

| Document | Description |
| --- | --- |
| [Windows installation](docs/INSTALLATION_WINDOWS.md) | Local development and service setup |
| [Defense and demonstration](docs/DEFENSE_GUIDE.md) | Demo scenarios and technical explanation |
| [Agentic roadmap](docs/AGENTIC_ROADMAP.md) | Agent implementation decisions |
| [Evaluation report](docs/EVALUATION_REPORT.md) | RAG benchmark and evidence |
| [Android release guide](docs/ANDROID_RELEASE.md) | APK, device connectivity and release requirements |
| [Authenticated release checklist](docs/AUTHENTICATED_RELEASE_CHECKLIST.md) | Live identity, isolation and approval checks |
| [Campus geolocation](docs/CAMPUS_GEOLOCATION.md) | Campus coordinate sources and verification |
| [Corpus notes](data/README.md) | Local source and generated data handling |

## Academic release and author

**Version:** [v1.0.0 - Final academic release](https://github.com/mohamed-yawina/EMSI-ChatBot/tree/v1.0.0)  
**Author:** [Mohamed Yawina](https://github.com/mohamed-yawina)  
**Institution:** École Marocaine des Sciences de l'Ingénieur (EMSI) - Fifth-year Software Engineering  
**Status:** Academic defense completed; final source checkpoint archived in Git.

This project was developed with AI-assisted collaboration using ChatGPT and Codex. The student directed requirements, reviewed proposals, supplied feedback and executed validation checks. This disclosure describes the development process; it does not imply independent certification of authorship.

The repository does not grant permission to redistribute the EMSI brochure, credentials, user uploads or generated private corpus data. Use only source material and assets you are authorized to process.

---

**EMSI ChatBot** · Multimodal retrieval · Agentic AI · Mobile software engineering
