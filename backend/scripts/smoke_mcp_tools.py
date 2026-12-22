"""Opt-in embedded MCP/Groq/Qdrant smoke using public text and a synthetic image."""

import io
import json
import os
import sys
import time
from pathlib import Path

import anyio
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.services.agent_service import run_agent
from app.services.mcp_client import MCPToolClient
from app.services.mcp_server import TOOL_NAMES, create_mcp_server


def main() -> int:
    client = MCPToolClient(create_mcp_server())
    listing = anyio.run(client.discover)
    print(json.dumps({"check": "discovery", "tools": [tool.name for tool in listing]}), flush=True)
    assert set(tool.name for tool in listing) == set(TOOL_NAMES)

    started = time.monotonic()
    programs = run_agent("Quelles sont toutes les filières proposées par l'EMSI ?")
    pages = sorted({source.page for source in programs.sources})
    programs_ok = programs.status == "ok" and 9 in pages and programs.generation_calls == 1
    print(json.dumps({"check": "agent_documents", "passed": programs_ok, "status": programs.status,
                      "pages": pages, "seconds": round(time.monotonic() - started, 2)}), flush=True)

    started = time.monotonic()
    portrait = anyio.run(client.invoke, "search_images", {"question": "Photo du directeur général de l'EMSI"})
    portrait_ok = (portrait.status == "ok" and bool(portrait.images)
                   and all(image.caption_verified is True and image.page == 5 and image.caption_provenance
                           for image in portrait.images))
    print(json.dumps({"check": "mcp_images", "passed": portrait_ok, "status": portrait.status,
                      "pages": [image.page for image in portrait.images],
                      "seconds": round(time.monotonic() - started, 2)}), flush=True)

    unauthorized = anyio.run(client.invoke, "analyze_image", {"question": "What is visible?"})
    scoped_ok = unauthorized.status == "no_evidence"
    print(json.dumps({"check": "missing_attachment", "passed": scoped_ok}), flush=True)

    vision_ok = True
    if os.getenv("GROQ_VISION_MODEL") and os.getenv("GROQ_API_KEY"):
        buffer = io.BytesIO()
        Image.new("RGB", (224, 224), "blue").save(buffer, format="PNG")
        vision = MCPToolClient(create_mcp_server(authorized_image=buffer.getvalue()))
        observation = anyio.run(vision.invoke, "analyze_image", {"question": "Quelle couleur vois-tu ?"})
        vision_ok = observation.status == "ok" and bool(observation.observation) and not observation.sources
        print(json.dumps({"check": "mcp_vision", "passed": vision_ok, "status": observation.status}), flush=True)
    else:
        print(json.dumps({"check": "mcp_vision", "status": "not_configured"}), flush=True)
    return 0 if programs_ok and portrait_ok and scoped_ok and vision_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
