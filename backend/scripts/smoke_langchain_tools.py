"""Opt-in, single-call Groq tool-schema smoke test using a synthetic question."""

import json
import os
import sys
from pathlib import Path

import httpx
from langchain_core.utils.function_calling import convert_to_openai_tool

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.rag.tools import QuestionInput, create_rag_tools
from app.services.groq_service import GROQ_URL, MODEL


def main() -> int:
    model = os.getenv("GROQ_MODEL", MODEL).strip()
    api_key = os.getenv("GROQ_API_KEY", "").strip()
    if not model or not api_key:
        print(json.dumps({"model": model, "status": "not_configured"}))
        return 2

    tool = create_rag_tools()[0]
    payload = {
        "model": model,
        "messages": [{"role": "user", "content": "Call search_documents to look up EMSI programs in the brochure."}],
        "tools": [convert_to_openai_tool(tool)],
        "tool_choice": {"type": "function", "function": {"name": tool.name}},
        "max_completion_tokens": 256,
        "stream": False,
    }
    if model in {"openai/gpt-oss-20b", "openai/gpt-oss-120b"}:
        payload["reasoning_effort"] = "low"
    try:
        response = httpx.post(GROQ_URL, headers={"Authorization": f"Bearer {api_key}"},
                              json=payload, timeout=httpx.Timeout(30.0, connect=5.0))
        if response.is_error:
            print(json.dumps({"model": model, "status": "http_error", "http_status": response.status_code}))
            return 1
        calls = response.json()["choices"][0]["message"]["tool_calls"]
        if len(calls) != 1 or calls[0]["function"]["name"] != tool.name:
            raise ValueError("Unexpected tool selection")
        QuestionInput.model_validate_json(calls[0]["function"]["arguments"])
    except (httpx.HTTPError, ValueError, KeyError, IndexError, TypeError) as exc:
        print(json.dumps({"model": model, "status": "failed", "error_type": type(exc).__name__}))
        return 1
    print(json.dumps({"model": model, "status": "passed", "tool": tool.name, "valid_arguments": True}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
