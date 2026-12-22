# 🚀 EMSI ChatBot — Intelligent Multimodal AI Assistant

A full-stack AI-powered academic assistant combining **Classical RAG, Agentic RAG, Multimodal Retrieval, Voice Interaction and a Personalized 2.5D Avatar**.

[![Version](https://img.shields.io/badge/Version-v1.0.0-success)](https://github.com/mohamed-yawina/EMSI-ChatBot/tree/v1.0.0)
![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat&logo=flutter&logoColor=white)
![Python](https://img.shields.io/badge/Python-3776AB?style=flat&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat&logo=fastapi&logoColor=white)
![LangChain](https://img.shields.io/badge/LangChain-AI-1C3C3C)
![LangGraph](https://img.shields.io/badge/LangGraph-Agentic_AI-138D75)
![Qdrant](https://img.shields.io/badge/Qdrant-Vector_DB-DC244C)
![Supabase](https://img.shields.io/badge/Supabase-3ECF8E?style=flat&logo=supabase&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=flat&logo=docker&logoColor=white)
![Tests](https://img.shields.io/badge/Reported_Tests-378_Passed-success)

---

## 📌 Project Overview

**EMSI ChatBot** is an intelligent assistant designed to provide students and prospective students with reliable information about the École Marocaine des Sciences de l'Ingénieur (EMSI).

The application uses Retrieval-Augmented Generation (RAG) to retrieve relevant information from an authorized EMSI brochure and generate contextual answers using Large Language Models.

Unlike a traditional chatbot, EMSI ChatBot combines document retrieval, image understanding, autonomous AI agents, conversational memory, voice interaction and a personalized animated avatar.

The application supports both **Web and Android** through Flutter.

---

## ✨ Key Features

| Feature | Description |
|---|---|
| Classical RAG | Document-grounded question answering |
| Agentic RAG | Bounded AI agent orchestration |
| Multimodal RAG | Text and image retrieval |
| Vision AI | Understanding uploaded and captured images |
| MCP | Model Context Protocol integration |
| Human-in-the-Loop | Simulated human approval workflows |
| Conversational Memory | Context-aware follow-up questions |
| Authentication | Secure Supabase authentication |
| Personal Dashboard | User statistics and conversation management |
| Voice Assistant | French speech recognition and synthesis |
| Personalized Avatar | Animated 2.5D human portrait |
| Live Camera | Camera capture and gallery selection |
| Campus Map | Interactive map of 18 documented campuses |
| Bluetooth BLE | Compatible device discovery |
| NFC | Read-only NFC/NDEF tag reading |
| Dark Mode | Responsive light and dark interface |
| Docker Deployment | Containerized local application |

---

## 🧠 Artificial Intelligence

### Classical RAG

The classical RAG pipeline retrieves relevant documents from the vector database before generating an answer.

```mermaid
flowchart TD
    A["User Question"]
    B["BGE-M3 Embedding"]
    C["Qdrant Vector Database"]
    D["Document Retrieval and Ranking"]
    E["Relevant Context"]
    F["Groq LLM"]
    G["Answer with Validated References"]

    A --> B
    B --> C
    C --> D
    D --> E
    E --> F
    F --> G
```

Main capabilities:

- Semantic and lexical document ranking.
- Contextual query reformulation.
- Document-grounded answer generation.
- Source and page references.
- Safe responses when evidence is insufficient.

---

### Agentic RAG

The agentic RAG pipeline uses LangGraph to orchestrate bounded retrieval workflows.

The AI agent can select available tools, retrieve additional information and validate evidence before generating a response.

```mermaid
flowchart TD
    A["User Question"]
    B["AI Agent - LangGraph"]
    C["Tool Selection"]
    D["Search Documents"]
    E["Search Images"]
    F["Analyze Image"]
    G["Evidence Validation"]
    H{"Sufficient Evidence?"}
    I["Generate Answer"]
    J["Corrective Retrieval"]
    K["Clarification or Safe Refusal"]

    A --> B
    B --> C

    C --> D
    C --> E
    C --> F

    D --> G
    E --> G
    F --> G

    G --> H
    H -->|Yes| I
    H -->|Retry Within Budget| J
    H -->|Limit Reached| K

    J --> C
```

Technologies:

- LangChain
- LangGraph
- ReAct
- Model Context Protocol
- Groq API
- Human-in-the-Loop

Agentic execution is limited by iteration, tool and time budgets. It is disabled by default and can be enabled through the backend configuration.

---

## 🖼️ Multimodal RAG

EMSI ChatBot supports both textual and visual information retrieval.

### Text Processing

- PDF extraction
- Text chunking
- BGE-M3 embeddings
- Semantic search
- Qdrant indexing

### Image Processing

- PDF image extraction
- CLIP embeddings
- Visual similarity search
- Image relevance validation
- Document source association

```mermaid
flowchart TD
    A["EMSI Brochure PDF"]

    A --> B["Text Extraction"]
    A --> C["Image Extraction"]

    B --> D["Text Chunking"]
    D --> E["BGE-M3"]

    C --> F["CLIP"]

    E --> G[("Qdrant - emsi_text")]
    F --> H[("Qdrant - emsi_images")]

    G --> I["Multimodal RAG"]
    H --> I

    I --> J["Groq LLM"]
    J --> K["Text Answers and Relevant Images"]
```

### Historical Local Dataset

| Collection | Embedding Model | Indexed Points |
|---|---|---:|
| `emsi_text` | BGE-M3 | 118 |
| `emsi_images` | CLIP | 147 |
| **Total** | | **265** |

These counts reflect the recorded development environment.

The original brochure, generated embeddings, processed images and Qdrant storage are excluded from Git and must be provisioned separately.

---

## 🎙️ Intelligent Voice Assistant

The voice assistant allows users to interact with EMSI ChatBot through natural spoken conversations.

### Voice Pipeline

```mermaid
flowchart TD
    A["User Voice"]
    B["Speech-to-Text"]
    C["Text Question"]
    D["RAG and AI Agent"]
    E["LLM Response"]
    F["Text-to-Speech"]
    G["Audio Playback"]
    H["Avatar Lip Synchronization"]

    A --> B
    B --> C
    C --> D
    D --> E
    E --> F
    F --> G
    F --> H
```

Supported capabilities:

- French speech recognition.
- French text-to-speech.
- Automatic response playback.
- Voice interruption.
- Optional continuous conversation.
- Conversation transcription.
- Listening, thinking and speaking animations.

---

## 👤 Personalized Avatar — V6.6

EMSI ChatBot includes a personalized human avatar designed to improve the interaction between users and the AI assistant.

The avatar uses an advanced **2.5D portrait rendering approach**.

### Avatar Technologies

| Technology | Purpose |
|---|---|
| Depth Map | Simulated depth and facial relief |
| Mesh Deformation | Dynamic facial and body deformation |
| Lip Sync | Approximate synchronization of mouth movements |
| Viseme Approximation | French speech-derived mouth shapes |
| Expression Blending | Smooth facial transitions |
| Body Motion | Natural head and shoulder movements |
| Parallax | Depth-aware movement |
| Dynamic Lighting | Improved lighting and facial relief |
| Ambient Occlusion | Soft shadow simulation |

### Avatar States

- Idle
- Listening
- Thinking
- Speaking
- Blinking
- Error

### Avatar Assets

```text
mobile/assets/avatar/
├── idle.png
├── listening.png
├── thinking.png
├── speaking_closed.png
├── speaking_half.png
├── speaking_open.png
├── blinking.png
└── error.png
```

The avatar preserves its original visual identity while using continuous facial and body animations.

It is a simulated 2.5D avatar, not a reconstructed volumetric 3D model. Exact phoneme synchronization and measured rendering performance are not claimed.

---

## 📱 Mobile Capabilities

### Smart Camera

- Live camera preview
- Camera switching
- Photo capture
- Retake and confirmation
- Gallery selection
- Authenticated image uploads
- AI-assisted visual analysis

### Campus Navigation

- OpenStreetMap integration
- 18 documented EMSI campus coordinates
- GPS positioning with user consent
- Campus search and city filters
- Distance calculation
- Nearest-campus identification
- External map directions

### Bluetooth and NFC

- BLE discovery
- Android RSSI display
- Capability detection
- Explicit GATT connection on compatible browsers
- Read-only NFC tag scanning
- NDEF data interpretation

These functionalities depend on the device, browser, permissions and hardware compatibility.

---

## 🏗️ System Architecture

```mermaid
flowchart TD

    USER["User"]

    subgraph FRONTEND["Frontend - Flutter"]
        WEB["Flutter Web"]
        ANDROID["Flutter Android"]
        AVATAR["Personalized Voice Avatar"]
        CAMERA["Camera and Gallery"]
        MAP["Campus Map, BLE and NFC"]
    end

    subgraph BACKEND["Backend - FastAPI"]
        API["REST API"]
        AUTH["JWT Authentication"]
        RAG["Classical RAG"]
        AGENT["LangGraph Agent"]
        TOOLS["LangChain / MCP Tools"]
        MEMORY["Conversation Memory"]
        VISION["Vision Service"]
        HITL["Simulated Human Approval"]
    end

    subgraph AI["Artificial Intelligence"]
        BGE["BGE-M3"]
        CLIP["CLIP"]
        GROQ["Groq LLM"]
        GROQV["Groq Vision"]
    end

    subgraph DATA["Data Layer"]
        QTEXT[("Qdrant Text")]
        QIMAGE[("Qdrant Images")]
        POSTGRES[("Supabase PostgreSQL")]
        STORAGE[("Private Storage")]
        SUPAAUTH["Supabase Auth"]
    end

    USER --> WEB
    USER --> ANDROID

    WEB --> API
    ANDROID --> API

    WEB --> AVATAR
    ANDROID --> AVATAR
    ANDROID --> CAMERA
    ANDROID --> MAP

    WEB --> SUPAAUTH
    ANDROID --> SUPAAUTH

    API --> AUTH
    AUTH --> SUPAAUTH

    API --> RAG
    API --> AGENT
    API --> MEMORY
    API --> VISION

    AGENT --> TOOLS
    AGENT -.-> HITL

    TOOLS --> RAG
    TOOLS --> VISION

    RAG --> BGE
    RAG --> CLIP
    RAG --> GROQ

    BGE --> QTEXT
    CLIP --> QIMAGE

    MEMORY --> POSTGRES
    VISION --> GROQV
    VISION --> STORAGE
```

---

## 🛠️ Technology Stack

### Frontend

| Technology | Purpose |
|---|---|
| Flutter | Cross-platform application |
| Dart | Programming language |
| Material 3 | User interface design |
| Supabase Flutter | Authentication and persistence |
| Flutter Map | Campus maps |
| Geolocator | GPS positioning |
| speech_to_text | Speech recognition |
| flutter_tts | Voice synthesis |
| Camera | Live image capture |
| Flutter Blue Plus | Bluetooth BLE |
| NFC Manager | NFC integration |

### Backend

| Technology | Purpose |
|---|---|
| Python | Backend programming |
| FastAPI | REST API |
| Uvicorn | Application server |
| Pydantic | Data validation |
| LangChain | AI tool integration |
| LangGraph | Agent workflow orchestration |
| MCP | Tool communication |
| Groq | LLM and Vision generation |
| Sentence Transformers | Text embeddings |
| Transformers | Visual embeddings |

### Database and Infrastructure

| Technology | Purpose |
|---|---|
| Qdrant | Vector database |
| Supabase | Authentication and managed data |
| PostgreSQL | Conversation persistence |
| Supabase Storage | Private image storage |
| Docker | Containerization |
| Docker Compose | Local service orchestration |
| Nginx | Web application serving |
| GitHub | Source control |

---

## 📂 Project Structure

```text
EMSI-ChatBot/
│
├── backend/
│   ├── app/
│   │   ├── api/
│   │   ├── core/
│   │   ├── models/
│   │   ├── rag/
│   │   ├── security/
│   │   ├── services/
│   │   └── main.py
│   │
│   ├── scripts/
│   │   ├── extract_pdf.py
│   │   ├── chunk_text.py
│   │   ├── embed_text.py
│   │   ├── embed_images.py
│   │   ├── index_qdrant.py
│   │   └── evaluate_rag.py
│   │
│   ├── tests/
│   └── requirements.txt
│
├── mobile/
│   ├── lib/
│   │   ├── app/
│   │   ├── auth/
│   │   ├── models/
│   │   ├── screens/
│   │   ├── services/
│   │   ├── theme/
│   │   ├── widgets/
│   │   └── main.dart
│   │
│   ├── assets/
│   │   └── avatar/
│   ├── android/
│   ├── web/
│   ├── test/
│   ├── Dockerfile
│   └── pubspec.yaml
│
├── supabase/
│   ├── migrations/
│   └── scripts/
│
├── data/
├── docs/
├── .env.example
├── Dockerfile.backend
├── docker-compose.yml
└── README.md
```

---

## ⚙️ Installation and Setup

### Prerequisites

- Git
- Docker Desktop
- Docker Compose V2
- Python 3.11 for native backend development
- Compatible Flutter SDK for native development
- Groq API account
- Supabase project
- Authorized EMSI brochure and prepared Qdrant data

> [!IMPORTANT]
> The source repository does not include private credentials, the EMSI brochure,
> generated corpus assets or Qdrant database contents.
>
> The application requires pre-existing `emsi_text` and `emsi_images`
> collections. Normal startup does not automatically create or index them.

See [Corpus Setup](data/README.md) and
[Windows Installation Guide](docs/INSTALLATION_WINDOWS.md).

### 1. Clone Repository

```bash
git clone https://github.com/mohamed-yawina/EMSI-ChatBot.git

cd EMSI-ChatBot

git checkout v1.0.0
```

### 2. Configure Environment Variables

Create a local environment file using PowerShell.

```powershell
if (-not (Test-Path .env)) {
    Copy-Item .env.example .env
}

notepad .env
```

Example configuration:

```env
GROQ_API_KEY=your_groq_api_key
GROQ_MODEL=your_available_groq_model
GROQ_VISION_MODEL=your_available_vision_model

SUPABASE_URL=https://your-project.supabase.co
SUPABASE_PUBLISHABLE_KEY=your_publishable_key
SUPABASE_SERVICE_ROLE_KEY=your_server_only_key

EMSI_AGENTIC_ENABLED=false

FLUTTER_API_BASE_URL=http://localhost:8000
QDRANT_VOLUME_NAME=emsi-chatbot_qdrant_storage
```

Never commit real credentials.

The Groq API key and Supabase service-role key must remain on the backend.

### 3. Configure Supabase

Review and manually apply the migrations:

```text
supabase/migrations/
├── 20261118_mission20_conversations.sql
└── 20261119_mission21_private_chat_uploads.sql
```

Documentation:

- [Supabase Setup](docs/MISSION20_SUPABASE_SETUP.md)
- [Private Vision Uploads](docs/MISSION21_VISION_SETUP.md)

### 4. Start Application

Once the runtime data and configuration are ready:

```powershell
docker compose config --quiet

docker compose up -d --build
```

Check running services:

```powershell
docker compose ps
```

### 5. Access Application

| Service | URL |
|---|---|
| Flutter Web | http://localhost:8080 |
| FastAPI Backend | http://localhost:8000 |
| Swagger API | http://localhost:8000/docs |
| Health Check | http://localhost:8000/health |
| Qdrant | http://localhost:6333 |

### 6. Stop Application

```powershell
docker compose down
```

> [!WARNING]
> Do not use `docker compose down -v` for normal shutdown.
> This can delete important Docker volumes.

---

## 🔌 REST API

| Method | Endpoint | Description |
|---|---|---|
| GET | `/health` | Backend process health |
| POST | `/api/chat` | Anonymous compatibility chat |
| POST | `/api/chat/test` | API contract check |
| GET | `/api/images` | Brochure image metadata |
| GET | `/api/cache/stats` | Cache statistics |
| GET | `/api/users/me` | Authenticated user |
| POST | `/api/conversations/{id}/chat` | Persistent authenticated chat |
| POST | `/api/conversations/{id}/vision` | Authenticated image analysis |
| POST | `/api/conversations/{id}/approvals` | Simulated approval proposal |
| POST | `/api/conversations/{id}/approvals/{approval_id}/decision` | Approval decision |

### Example Request

```json
{
  "question": "Quelles sont les filières proposées par l'EMSI ?",
  "use_llm": true,
  "include_images": false,
  "history": []
}
```

The API returns the generated answer, validated source references and relevant images when available.

---

## 🔐 Security

The application implements multiple security mechanisms:

- Supabase JWT authentication.
- JWT signature and claim validation.
- Public signing key verification through JWKS.
- Owner-scoped conversation access.
- PostgreSQL Row Level Security.
- Private image storage.
- Server-side secret management.
- File upload validation.
- Bounded AI agent execution.
- Allowlisted AI tools.
- Simulated human approval expiration.
- Replay protection for approval decisions.
- Sensitive information redaction.

Camera, microphone, GPS and hardware integrations require appropriate user permissions.

The academic prototype requires additional public deployment security review. Anonymous compatibility routes and permissive CORS should not be exposed without hardening.

---

## 📊 Testing and Quality Assurance

### Automated Test Results

The recorded final validation was performed on 21 December 2026.

| Test Category | Result |
|---|---:|
| Backend Tests | 261 Passed |
| Flutter Tests | 117 Passed |
| **Total Successful Tests** | **378** |
| Backend Skipped Tests | 1 |
| Flutter Static Analysis | No Issues Found |
| Docker Web Build | Successful |

These results were reported during the final development validation. They are not a live CI status.

### Backend Tests

From the repository root, after installing the backend dependencies:

```powershell
& .\backend\.venv\Scripts\python.exe -m pip install pytest

& .\backend\.venv\Scripts\python.exe -m pytest .\backend\tests -q
```

### Flutter Tests

```powershell
cd mobile

flutter pub get

flutter analyze

flutter test
```

---

## 📈 RAG Evaluation

A limited live benchmark was conducted on 18 December 2026 to compare Classical RAG and Agentic RAG.

| Metric | Classical RAG | Agentic RAG |
|---|---:|---:|
| Recall@5 | 0.667 | 0.667 |
| nDCG@5 | 0.667 | 0.667 |
| MRR@10 | 0.700 | 0.700 |
| Cold Answer Correctness | 5/5 | 5/5 |
| Overall Answer Correctness | 7/7 | 6/7 |
| Correct Refusals | 2/2 | 2/2 |
| Relevant Returned Images | 7/7 | 7/7 |

The agentic pipeline encountered a Groq HTTP 429 rate-limit error during one warm request.

The benchmark is based on a small development dataset and does not establish a general performance advantage.

For detailed results, see the
[Evaluation Report](docs/EVALUATION_REPORT.md).

---

## 📚 Documentation

| Document | Description |
|---|---|
| [Windows Installation](docs/INSTALLATION_WINDOWS.md) | Installation and configuration |
| [Agentic Roadmap](docs/AGENTIC_ROADMAP.md) | Agentic AI development |
| [Defense Guide](docs/DEFENSE_GUIDE.md) | Academic demonstration |
| [Evaluation Report](docs/EVALUATION_REPORT.md) | RAG evaluation and metrics |
| [Android Release](docs/ANDROID_RELEASE.md) | Android deployment |
| [Campus Geolocation](docs/CAMPUS_GEOLOCATION.md) | Campus verification |
| [Release Checklist](docs/AUTHENTICATED_RELEASE_CHECKLIST.md) | Authenticated release validation |
| [Supabase Setup](docs/MISSION20_SUPABASE_SETUP.md) | Database and authentication |
| [Vision Setup](docs/MISSION21_VISION_SETUP.md) | Private image analysis |

---

## 🤖 Responsible AI and LLMography

The development process follows a collaborative Human-AI approach.

ChatGPT and Codex were used to assist with:

- Technical research and architecture planning.
- Code implementation.
- Debugging and problem-solving.
- Test generation.
- Documentation.
- User interface improvements.

Human participation included:

- Project requirements and objectives.
- Technology selection.
- Feature prioritization.
- Technical decisions and corrections.
- Execution of validation tests.
- Review and acceptance of results.

An indicative LLMography assessment characterized the project as
**Label C — Human-AI Co-produced**, with strong human direction.

This classification is not an official certification or academic grade.

---

## 🚧 Current Limitations and Future Improvements

- Signed Android release APK and physical device testing.
- Additional BLE and NFC hardware validation.
- Extended two-user Supabase security validation.
- Broader held-out RAG evaluation.
- GPU-accelerated inference where appropriate.
- Further avatar performance profiling.
- Exact phoneme-based lip synchronization.
- Production HTTPS and deployment hardening.
- Secure backup and recovery procedures.

---

## 🏆 Academic Release

| Information | Details |
|---|---|
| Project | EMSI ChatBot |
| Version | v1.0.0 |
| Status | Academic Defense Completed |
| Final Source Checkpoint | `51db0da` |
| Academic Branch | `feat/agentic-rag` |
| Automated Tests Passed | 378 |
| Academic Year | 2026–2027 |

[View Academic Release v1.0.0](https://github.com/mohamed-yawina/EMSI-ChatBot/tree/v1.0.0)

---

## 👨‍💻 Author

### Mohamed Yawina

**Software Engineering Student — EMSI**

Areas of interest:

- Software Engineering
- Artificial Intelligence
- Generative AI
- Agentic AI
- Full-Stack Development
- Mobile Application Development
- Cloud and DevOps

[![GitHub](https://img.shields.io/badge/GitHub-mohamed--yawina-181717?style=for-the-badge&logo=github)](https://github.com/mohamed-yawina)

### Academic Institution

École Marocaine des Sciences de l'Ingénieur — EMSI

Casablanca, Morocco

---

## 🙏 Acknowledgments

Special thanks to the academic instructors, the EMSI community and the
open-source communities supporting Flutter, FastAPI, LangChain, LangGraph,
Qdrant and Supabase.

The source repository does not grant permission to redistribute
restricted source documents, confidential data or third-party assets.

---

<div align="center">

### 🚀 EMSI ChatBot

**Intelligent Retrieval. Agentic Intelligence. Human-Centered Interaction.**

Developed by **Mohamed Yawina**

Academic Release **v1.0.0**

</div>
