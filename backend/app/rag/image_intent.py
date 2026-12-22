"""Conservative image-request and person-reference detection."""

from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass


def _norm(value: str) -> str:
    from app.rag.ranking_policy import repair_common_mojibake

    value = repair_common_mojibake(str(value or ""))
    value = unicodedata.normalize("NFKD", str(value or "").lower())
    return "".join(c for c in value if not unicodedata.combining(c))


@dataclass(frozen=True)
class ImageIntent:
    requested: bool
    query: str
    person_target: str | None = None
    mode: str = "generic"


_IMAGE_WORDS = re.compile(r"\b(photo(?:s)?|image(?:s)?|portrait|visuel(?:s)?|illustration(?:s)?)\b")
_PERSON_ROLES = re.compile(
    r"\b((?:directeur|directrice) general adjoint(?:e)?|"
    r"directeur adjoint|directrice adjointe|"
    r"(?:directeur|directrice) general(?:e)?|general director|director general|"
    r"\bdg\b|president(?:e)?|fondateur|fondatrice|doyen(?:ne)?|professeur(?:e)?|"
    r"responsable|directeur|directrice)\b"
)
_PERSON_REQUEST = re.compile(
    r"\b(photo|image|portrait)\s+(?:de la|de l\s*\x27|de|du|d\s*\x27|"
    r"of the|of)\s+(.+)$"
)
_ANAPHOR = re.compile(r"\b(sa|son|ses)\s+(?:photo|image|portrait)\b")
_EVENT_WORDS = re.compile(r"\b(evenement|conference|ceremonie|remise des diplomes|forum|journee portes ouvertes)\b")
_EVENT_SUBJECT = re.compile(
    r"^(?:l\s+)?(?:evenement|conference|ceremonie|remise des diplomes|forum|"
    r"journee portes ouvertes)\b"
)
_LAB_WORDS = re.compile(r"\b(laboratoires?|labos?|ateliers?|salles?)\b")
_LAB_SUBJECT = re.compile(r"^(?:(?:un|une|des|les|le|la)\s+)?" + _LAB_WORDS.pattern)
_ROLE_EQUIVALENTS = {
    "dg": "directeur general",
    "general director": "directeur general",
    "director general": "directeur general",
    "directeur general": "directeur general",
    "directeur generale": "directeur general",
    "directrice generale": "directeur general",
}
_IDENTITY_STOP_WORDS = {
    "portrait", "photo", "photographie", "image", "monsieur", "madame",
    "mr", "mme", "directeur", "directrice", "general", "generale",
    "president", "presidente", "professeur", "professeure", "responsable",
    "fondateur", "fondatrice", "doyen", "doyenne", "emsi", "de", "du",
    "des", "la", "le", "les", "un", "une", "the", "of",
}


def _canonical_role(value: str) -> str:
    normalized = re.sub(r"\s+", " ", _norm(value).strip())
    return _ROLE_EQUIVALENTS.get(normalized, normalized)


def resolve_image_intent(question: str, history=()) -> ImageIntent:
    """Classify explicit image requests; resolve simple possessive follow-ups."""
    normalized = _norm(question).strip()
    requested = bool(_IMAGE_WORDS.search(normalized)) or bool(
        re.search(
            r"\b(montre|affiche)\b.+\b(campus|batiment|ecole|laboratoires?|labos?|ateliers?|salles?|"
            r"evenement|conference|ceremonie|forum)\b",
            normalized,
        )
    )
    if not requested:
        return ImageIntent(False, question.strip())

    target = normalized
    if _ANAPHOR.search(normalized):
        previous_user = next(
            (str(turn.get("content", "")) for turn in reversed(history)
             if isinstance(turn, dict) and turn.get("role") == "user"),
            "",
        )
        previous = _norm(previous_user)
        role = _PERSON_ROLES.search(previous)
        if role:
            target = f"photo du {_canonical_role(role.group(1))}"
        else:
            # A campus referent is safe as an image search phrase, but does not
            # imply that a picture depicts an individual.
            campus = re.search(r"\b(casablanca|rabat|marrakech|fes|tanger|casa anfa)\b", previous)
            if campus:
                target = f"photo du campus {campus.group(1)}"

    person_match = _PERSON_REQUEST.search(target)
    person_target = person_match.group(2).strip(" .?!") if person_match else None
    if person_target:
        if _EVENT_SUBJECT.match(person_target):
            # A grammatical object beginning with an event is not evidence
            # that the request targets a person ("photo de la cérémonie...").
            person_target = None
        elif _LAB_SUBJECT.match(person_target) or re.match(r"^(?:campus|site|batiment|ecole|logo|ville|brochure|emsi)\b", person_target):
            person_target = None
        else:
            role = _PERSON_ROLES.search(person_target)
            if role:
                person_target = _canonical_role(role.group(0))
    if person_target:
        mode = "person"
    elif _EVENT_WORDS.search(target):
        mode = "event"
    elif re.search(r"\b(campus|site|implantation)\b", target):
        mode = "campus"
    elif _LAB_WORDS.search(target):
        mode = "laboratory"
    elif re.search(r"\b(brochure|document|documents)\b", target):
        mode = "brochure"
    else:
        mode = "generic"
    return ImageIntent(True, target, person_target, mode)


def image_matches_person_evidence(image: dict, documents: list[dict], target: str) -> bool:
    """Require a verified caption and documentary evidence of the same identity."""
    if image.get("caption_verified") is not True:
        return False
    caption = _norm(image.get("caption") or "")
    wanted = _canonical_role(target)
    if not caption or not wanted:
        return False
    source = str(image.get("source", "")).casefold()
    page = str(image.get("page", ""))
    caption_roles = [
        _canonical_role(match.group(1))
        for match in _PERSON_ROLES.finditer(caption)
    ]
    target_is_role = wanted in {
        _canonical_role(role) for role in _PERSON_ROLES.findall(target)
    } or wanted in {
        "directeur general", "directeur", "directrice", "president",
        "fondateur", "fondatrice", "doyen", "professeur", "responsable",
    }
    if caption_roles and target_is_role and wanted not in caption_roles:
        # An explicit but different role label must not be overridden by a
        # nearby mention elsewhere on the page.
        return False

    # A requested identifier must also occur in documentary text on the same page.
    if wanted in caption:
        return any(
            str(doc.get("source", "")).casefold() == source
            and str(doc.get("page", "")) == page
            and wanted in _norm(doc.get("content", ""))
            for doc in documents
        )

    if target_is_role and caption_roles and wanted in caption_roles:
        # The role is explicitly stated in the verified caption, but the
        # document text must independently contain the same role on that page.
        return any(
            str(doc.get("source", "")).casefold() == source
            and str(doc.get("page", "")) == page
            and wanted in _norm(doc.get("content", ""))
            for doc in documents
        )

    # Some brochures caption the portrait with a person's name and state their
    # role immediately beside it in text. Require at least two identifying
    # caption terms and require them near the role in the same extracted passage;
    # page co-occurrence alone is never sufficient.
    identity_terms = {
        token for token in re.findall(r"[a-z0-9]{3,}", caption)
        if token not in _IDENTITY_STOP_WORDS
    }
    if len(identity_terms) < 2:
        return False
    for doc in documents:
        if (
            str(doc.get("source", "")).casefold() != source
            or str(doc.get("page", "")) != page
        ):
            continue
        content = _norm(doc.get("content", ""))
        for match in re.finditer(re.escape(wanted), content):
            window = content[max(0, match.start() - 180):match.end() + 180]
            if identity_terms.issubset(set(re.findall(r"[a-z0-9]{3,}", window))):
                return True
    return False
