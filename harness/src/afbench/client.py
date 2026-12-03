"""One streaming chat completion request and its timings.

Errors are recorded as short codes only. Exception messages and response bodies are never kept,
because they can echo request headers and therefore the API key.
"""

import itertools
import json
import time

import httpx


def completions_url(base_url):
    base = base_url.rstrip("/").removesuffix("/v1")
    return f"{base}/v1/chat/completions"


def run_request(client, url, headers, payload):
    """Send one request and return its record. Never raises for HTTP or stream problems."""
    arrivals = []
    usage_tokens = None
    status = None
    error = None
    done = False
    start = time.perf_counter()
    try:
        with client.stream("POST", url, headers=headers, json=payload) as response:
            status = response.status_code
            if status != 200:
                error = f"http_{status}"
            else:
                for line in response.iter_lines():
                    if not line.startswith("data:"):
                        continue
                    data = line.removeprefix("data:").strip()
                    if data == "[DONE]":
                        done = True
                        break
                    event = json.loads(data)
                    if event.get("error"):
                        error = "stream_error"
                        break
                    usage = event.get("usage")
                    if usage and usage.get("completion_tokens") is not None:
                        usage_tokens = int(usage["completion_tokens"])
                    for choice in event.get("choices") or []:
                        delta = choice.get("delta") or {}
                        if delta.get("content") or delta.get("reasoning_content"):
                            arrivals.append(time.perf_counter())
    except httpx.HTTPError as exc:
        error = type(exc).__name__
    except (ValueError, TypeError, AttributeError):
        error = "invalid_response"
    end = time.perf_counter()

    if error is None and not done:
        error = "incomplete_stream"
    if error is None and not arrivals:
        error = "no_content"

    from_usage = usage_tokens is not None
    return {
        "status": status,
        "error": error,
        "ttft_s": arrivals[0] - start if arrivals else None,
        "total_s": end - start,
        "output_tokens": usage_tokens if from_usage else len(arrivals),
        "token_count_method": "usage" if from_usage else "chunks",
        # gaps between content chunks; one chunk can carry more than one token
        "inter_token_s": [b - a for a, b in itertools.pairwise(arrivals)],
    }
