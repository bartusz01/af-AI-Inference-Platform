"""Run one concurrency level."""

import json
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import httpx

from afbench.client import completions_url, run_request
from afbench.stats import summarize

# works from a source checkout or an editable install
DATA_DIR = Path(__file__).resolve().parents[2] / "data"
# not part of any prompt set, so the warm-up does not prime the cache for a measured prompt
WARMUP_PROMPT = "Reply with a short greeting."


def load_prompts(name):
    return json.loads((DATA_DIR / f"{name}.json").read_text(encoding="utf-8"))


def run_level(key, concurrency, prompts, config):
    """Run one warm-up request, then the measured ones with `concurrency` in flight."""
    url = completions_url(config["base_url"])
    headers = {"Authorization": f"Bearer {key}"}

    def payload(prompt):
        return {
            "model": config["model"],
            "messages": [{"role": "user", "content": prompt}],
            "max_tokens": config["max_tokens"],
            "temperature": 0,
            "seed": config["seed"],
            "stream": True,
            "stream_options": {"include_usage": True},
        }

    limits = httpx.Limits(max_connections=concurrency, max_keepalive_connections=concurrency)
    # trust_env=False: never send the key through a proxy picked up from the environment
    with httpx.Client(timeout=config["timeout_s"], limits=limits, trust_env=False) as client:
        warmup = run_request(client, url, headers, payload(WARMUP_PROMPT))

        def one(index):
            prompt = prompts[index % len(prompts)]
            record = run_request(client, url, headers, payload(prompt["text"]))
            return {"index": index, "prompt_id": prompt["id"], **record}

        start = time.perf_counter()
        with ThreadPoolExecutor(max_workers=concurrency) as pool:
            results = list(pool.map(one, range(config["requests_per_level"])))
        wall_time = time.perf_counter() - start

    return {
        "summary": summarize(concurrency, results, wall_time),
        "warmup": warmup,
        "requests": results,
    }
