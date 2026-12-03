"""Percentiles and per-level summaries. Times are in seconds."""

import math


def percentile(values, pct):
    """Percentile with linear interpolation between closest ranks; None if there are no values."""
    if not values:
        return None
    ordered = sorted(values)
    rank = (len(ordered) - 1) * pct / 100
    low = math.floor(rank)
    high = math.ceil(rank)
    return ordered[low] + (ordered[high] - ordered[low]) * (rank - low)


def _percentiles(values):
    return {f"p{p}": percentile(values, p) for p in (50, 95, 99)}


def summarize(concurrency, results, wall_time):
    """Summarize the measured (non warm-up) requests of one concurrency level.

    Latency and token figures use successful requests only.
    """
    ok = [r for r in results if r["error"] is None]
    rates = [r["output_tokens"] / r["total_s"] for r in ok if r["total_s"] > 0]
    tokens = sum(r["output_tokens"] for r in ok)
    return {
        "concurrency": concurrency,
        "requests": len(results),
        "errors": len(results) - len(ok),
        "error_rate": (len(results) - len(ok)) / len(results) if results else None,
        "wall_time_s": wall_time,
        "ttft_s": _percentiles([r["ttft_s"] for r in ok]),
        "total_s": _percentiles([r["total_s"] for r in ok]),
        "inter_token_s": _percentiles([gap for r in ok for gap in r["inter_token_s"]]),
        "output_tokens": tokens,
        "mean_tokens_per_s_per_request": sum(rates) / len(rates) if rates else None,
        "aggregate_tokens_per_s": tokens / wall_time if ok and wall_time > 0 else None,
        "token_count_methods": sorted({r["token_count_method"] for r in ok}),
    }
