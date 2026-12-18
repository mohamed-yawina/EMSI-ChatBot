# Mission 40 evaluation report

## Scope and method

Live run on 2026-12-18 using the existing CPU-only Docker stack, Qdrant collections, cached BGE-M3/CLIP models and Groq `openai/gpt-oss-20b`. The current checkout was mounted read-only into a disposable backend container. Existing pinned agent dependencies were installed in that container only. The normal backend was stopped to preserve heavy-work exclusivity and restored healthy afterward. No indexing or Qdrant payload changes were performed. Existing volumes were preserved.

The versioned runner is [evaluate_rag.py](../backend/scripts/evaluate_rag.py). It calls the classical chat implementation and the existing ReAct/MCP agent with at most two iterations and tool calls. Five development cases were run cold for each path. Programs and laboratories received an immediate warm repeat, for 14 total requests. Before each cold run, it clears response and image caches, stops CLIP and confirms BGE release. Cold still includes shared OS/model disk caches, and the classical path ran first. Warm timings include normal cache behavior, including the classical full-answer cache. Timings cover the in-process request only.

## Reviewed ground truth

| Case | Verified target | Expected behavior |
| --- | --- | --- |
| Programs | Brochure-EMSI.pdf page 9, both extracted catalog chunks | Six distinct engineering programs (IIR, IAII, GI, GESI, GC, GF), with page 9 citation. |
| Director portrait | Page 5, page_5_image_1.jpeg | Verified identity and caption, with page 5 citation. |
| Laboratories | page_14_image_1.jpeg, page_31_image_2.jpeg, page_32_image_3.jpeg | Laboratory activity and equipment with page citations. |
| Deputy director portrait | No verified image linkage in the reviewed brochure | Explicit abstention without images or sources. |
| Admission conditions | No explicit verified criteria in the existing Mission 32 development case | Cautious refusal and no sources. |

Sources are the local page 9 extracted chunks, the [verified portrait manifest](../backend/scripts/verified_image_captions.json), and the [Mission 32 smoke set](AGENTIC_ROADMAP.md#mission-32-retrieval-smoke-set). The laboratory assets on pages 14, 31 and 32 were visually rechecked individually. Page 31 image 1 is a portrait, page 32 images 1 and 4 are logos and image 2 depicts people using a laptop. Page 7 graduation is the previously documented confounder. Only the three visually verified equipment/activity assets count as positives. This is a development set with limited relevance judgments.

## Metrics

Ranking is measured on ordered candidates returned by the real isolated retrievers, before final documentary validation. Text uses unique source/page keys, images use exact asset filenames. For multiple calls, candidates preserve first occurrence order. Recall@5 is labeled hits divided by labeled positives. nDCG@5 uses binary gains with log discount and ideal ranking of the labels. MRR@10 uses reciprocal rank of the first labeled positive. Negatives have no relevant set, so ranking is undefined. Warm repeats are excluded from ranking because cache hits can bypass the workers.

Answer correctness uses the required program terms, verified positive image matches or explicit supported refusals, plus absence of provider failure. The successful program answers were reviewed against all six catalog titles. Citation accuracy is reference-level agreement with the expected source/page set, macro-averaged over responses containing citations. Other program pages in the fallback contain relevant individual program details but are outside the strict catalog label set. Refusal quality requires explicit abstention without sources/images, with no infrastructure failure. Image relevance is the fraction of returned assets matching the reviewed labels. Missing outputs are represented by NA where a denominator is undefined.

## Live results

| Metric | Classical | Agentic |
| --- | ---: | ---: |
| Cold Recall@5 (3 positive cases) | 0.667 | 0.667 |
| Cold nDCG@5 (3 positive cases) | 0.667 | 0.667 |
| Cold MRR@10 (3 positive cases) | 0.700 | 0.700 |
| Cold answer correctness | 5/5 | 5/5 |
| All-run answer correctness | 7/7 | 6/7 |
| Cold citation accuracy (3 cited responses) | 100% | 100% |
| All-run citation accuracy (macro, 5 cited responses) | 100% | 82.5% |
| All-run refusal quality | 2/2 | 2/2 |
| All-run image relevance | 7/7 | 7/7 |
| Cold latency median (5 cases) | 11.173 s | 8.606 s |
| Cold latency mean (5 cases) | 11.172 s | 8.846 s |
| Warm latency mean (2 cases) | 0.0025 s | 0.779 s |

| Case | Recall@5 / nDCG@5 / MRR@10 (both) | Classical cold / warm (s) | Agentic cold / warm (s) | Observed outcome |
| --- | --- | ---: | ---: | --- |
| Programs | 0 / 0 / 0.100 | 20.469 / 0.001 | 5.667 / 1.092 | Both cold answers list all six with page 9 citations. Warm agent generation failed (Groq HTTP 429); excerpt fallback cites 8 pages, 1 matching the catalog label. |
| Director portrait | 1 / 1 / 1 | 11.515 / NA | 12.084 / NA | Verified image and source page 5 on both paths. |
| Laboratories | 1 / 1 / 1 | 8.800 / 0.004 | 8.606 / 0.466 | All three verified assets, pages 14, 32, 31, on both cold and warm paths. |
| Deputy director portrait | NA | 11.173 / NA | 12.860 / NA | Both abstained with no citations or images. Agent blocked a duplicate action. |
| Admission conditions | NA | 3.903 / NA | 5.015 / NA | Both refused with no sources. Agent blocked a duplicate action. |

Both paths produced the same ordered cold candidate lists for positive cases. The catalog page was tenth (16, 14, 15, 20, 17, 19, 18, 4, 5, 9), then promoted during evidence selection. Portrait candidate list contains only the verified page 5 asset. The laboratory candidate order was page_14_image_1, page_32_image_3, page_31_image_2, page_22_image_1, page_12_image_1, page_16_image_1, page_33_image_1, page_9_image_2, page_30_image_1, page_10_image_1 (all JPEG). Candidate retrieval for the negative portrait surfaced the director image, correctly rejected during evidence validation.

The results show equal candidate-ranking quality and cold correctness on these cases. Catalog rank is weak even though evidence promotion recovers the correct answer. The agent encountered a provider rate limit on its warm program repeat. Classical warm text uses its existing full response cache and avoids that call. Model imports and disk caching affected timing, so the cold mean difference cannot establish a speed advantage. The minimum observed pre-CLIP available memory was 4121 MiB, above the existing 4096 MiB gate. Broader held-out cases, duration and campus examples, repeated randomized timings, authenticated isolation and private-upload evaluation remain pending.

## Reproduction

Run against the existing collections and a configured Groq account with only one heavy runner. Use an image already containing the pinned backend requirements. In PowerShell from the project root:

```powershell
docker compose stop backend
try {
    docker compose run --rm --no-deps -T -e LANGSMITH_TRACING=false -e LANGCHAIN_TRACING_V2=false -v "${PWD}/backend:/app/backend:ro" --entrypoint python backend /app/backend/scripts/evaluate_rag.py
} finally {
    docker compose start backend
}
```

For the existing older image used in this run, the temporary container installed the already pinned langchain-core 1.9.5, langgraph 1.3.4 and mcp 2.3.0 before dropping privileges to the normal application UID. Keep the production image unchanged. The runner emits JSON rows containing the actual answer, observed ranks, source/page pairs, filenames, errors and latency. Keep logs free of credentials. Targeted evaluator tests passed (2/2), and the live runner completed with exit code 0. The exit code indicates completion of the benchmark, including measured failures.
