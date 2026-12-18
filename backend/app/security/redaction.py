"""Redact credentials and signed URLs at agent/tool data boundaries."""

import os
import re

_SECRET_NAMES = ("GROQ_API_KEY", "SUPABASE_SERVICE_ROLE_KEY", "QDRANT_API_KEY")
_SIGNED_URL = re.compile(r"https?://[^\s<>\x22\x27]+[?&](?:token|signature|sig|x-amz-signature)=[^\s<>\x22\x27]+", re.IGNORECASE)
_BEARER = re.compile(r"\bBearer\s+[A-Za-z0-9._~+/=-]+", re.IGNORECASE)
_JWT = re.compile(r"\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b")


def redact_secrets(value):
    if isinstance(value, str):
        value = _SIGNED_URL.sub("[redacted URL]", value)
        value = _BEARER.sub("Bearer [redacted]", value)
        value = _JWT.sub("[redacted token]", value)
        for name in _SECRET_NAMES:
            secret = os.getenv(name, "").strip()
            if len(secret) >= 12:
                value = value.replace(secret, "[redacted]")
        return value
    if isinstance(value, list):
        return [redact_secrets(item) for item in value]
    if isinstance(value, dict):
        return {key: redact_secrets(item) for key, item in value.items()}
    return value
