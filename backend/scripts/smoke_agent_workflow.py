"""Opt-in, read-only Groq/Qdrant graph smoke. Run with no other heavy runner."""

import json
import os
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.services.agent_service import run_agent


def main() -> int:
    checks = (
        ("programs", "Quelles sont toutes les filières proposées par l'EMSI ?", True),
        ("portrait", "Montre-moi le portrait du directeur général de l'EMSI.", False),
        ("negative_portrait", "Montre-moi le portrait du directeur adjoint de l'EMSI.", False),
    )
    passed = True
    for name, query, use_llm in checks:
        started = time.monotonic()
        result = run_agent(query, use_llm=use_llm)
        pages = sorted({source.page for source in result.sources})
        if name == "programs":
            valid = result.status == "ok" and result.generation_calls == 1 and 9 in pages
        elif name == "portrait":
            valid = (result.status == "ok" and result.generation_calls == 0
                     and 5 in pages and bool(result.images)
                     and all(image.caption_verified is True for image in result.images))
        else:
            valid = result.status in {"no_evidence", "limit_reached"} and not result.images and not pages
        valid = valid and result.selector_calls > 0 and not any(error.code == "selector_failed" for error in result.errors)
        passed = passed and valid
        print(json.dumps({
            "check": name, "model": os.getenv("GROQ_MODEL", ""), "passed": valid,
            "status": result.status, "pages": pages, "tool_calls": result.tool_calls,
            "generation_calls": result.generation_calls, "errors": [error.code for error in result.errors],
            "iterations": result.iterations, "selector_calls": result.selector_calls,
            "actions": [action.model_dump() for action in result.actions],
            "seconds": round(time.monotonic() - started, 2),
        }), flush=True)
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
