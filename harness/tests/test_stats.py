import pytest

from afbench.stats import percentile, summarize


def test_percentile_interpolates():
    values = [4, 1, 3, 2, 5]
    assert percentile(values, 0) == 1
    assert percentile(values, 50) == 3
    assert percentile(values, 95) == pytest.approx(4.8)
    assert percentile(values, 99) == pytest.approx(4.96)
    assert percentile(values, 100) == 5


def test_percentile_edge_cases():
    assert percentile([], 50) is None
    assert percentile([7], 99) == 7


def test_summarize_excludes_failed_requests_from_latency():
    good = {
        "error": None,
        "ttft_s": 1.0,
        "total_s": 2.0,
        "output_tokens": 10,
        "token_count_method": "usage",
        "inter_token_s": [0.1],
    }
    bad = {**good, "error": "http_500", "total_s": 100.0}
    summary = summarize(2, [good, good, bad, bad], wall_time=4.0)
    assert summary["error_rate"] == 0.5
    assert summary["total_s"]["p99"] == 2.0
    assert summary["mean_tokens_per_s_per_request"] == 5.0
    assert summary["aggregate_tokens_per_s"] == 5.0
