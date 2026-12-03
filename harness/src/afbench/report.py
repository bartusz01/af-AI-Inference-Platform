"""Write the JSON result and the Markdown table."""

import json


def _num(value, digits=3):
    return "n/a" if value is None else f"{value:.{digits}f}"


def _triple(percentiles):
    return " / ".join(_num(percentiles[p]) for p in ("p50", "p95", "p99"))


def markdown(report):
    config = report["config"]
    lines = [
        "# Benchmark result",
        "",
        (f"Model `{config['model']}`, prompt set `{config['prompt_set']}`, "
        f"max tokens {config['max_tokens']}, {config['requests_per_level']} requests per level, "
        f"seed {config['seed']}, started {report['started_at']}."),
        "",
        ("| Concurrency | TTFT s (p50 / p95 / p99) | Total s (p50 / p95 / p99) "
        "| Inter-token s (p50 / p95 / p99) | Tokens/s per request | Aggregate tokens/s "
        "| Error rate | Token count |"),
        "|---|---|---|---|---|---|---|---|",
    ]
    for level in report["levels"]:
        s = level["summary"]
        lines.append(
            f"| {s['concurrency']} | {_triple(s['ttft_s'])} | {_triple(s['total_s'])} "
            f"| {_triple(s['inter_token_s'])} "
            f"| {_num(s['mean_tokens_per_s_per_request'], 1)} "
            f"| {_num(s['aggregate_tokens_per_s'], 1)} "
            f"| {s['error_rate']:.1%} | {', '.join(s['token_count_methods']) or 'n/a'} |"
        )
    return "\n".join(lines) + "\n"


def write(report, out):
    """Write `out` (JSON) and the Markdown table next to it."""
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    out.with_suffix(".md").write_text(markdown(report), encoding="utf-8")
