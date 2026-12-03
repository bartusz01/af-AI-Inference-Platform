import json

import pytest

from afbench.cli import main

SENTINEL = "sentinel-value-for-tests"
VARIABLE = "AFBENCH_TEST_VAR"


def run(server, tmp_path, model, concurrency):
    out = tmp_path / "result.json"
    argv = ["run", "--base-url", server.url, "--api-key-env", VARIABLE]
    argv += ["--concurrency", concurrency, "--requests-per-level", "3"]
    argv += ["--model", model, "--out", str(out)]
    return main(argv), out


@pytest.fixture(autouse=True)
def variable(monkeypatch):
    monkeypatch.setenv(VARIABLE, SENTINEL)


def test_normal_run(server, tmp_path, capsys):
    code, out = run(server, tmp_path, "ok", "1,2")
    assert code == 0
    levels = json.loads(out.read_text())["levels"]
    assert [lv["summary"]["concurrency"] for lv in levels] == [1, 2]
    for level in levels:
        # the warm-up is sent but not counted
        assert level["warmup"]["error"] is None
        assert level["summary"]["requests"] == 3
        assert level["summary"]["error_rate"] == 0
        assert level["summary"]["output_tokens"] == 15
        assert level["summary"]["token_count_methods"] == ["usage"]
        for record in level["requests"]:
            assert 0 < record["ttft_s"] <= record["total_s"]
            assert len(record["inter_token_s"]) == 2
    assert len(server.seen) == 8
    assert server.seen[0]["path"] == "/v1/chat/completions"
    assert server.seen[0]["auth"] == f"Bearer {SENTINEL}"
    assert server.seen[0]["body"]["stream"] is True
    written = out.read_text() + out.with_suffix(".md").read_text()
    assert SENTINEL not in written + capsys.readouterr().out


def test_counts_chunks_without_usage(server, tmp_path):
    code, out = run(server, tmp_path, "nousage", "1")
    summary = json.loads(out.read_text())["levels"][0]["summary"]
    assert code == 0
    assert summary["output_tokens"] == 9
    assert summary["token_count_methods"] == ["chunks"]


@pytest.mark.parametrize(
    ("model", "error"), [("http500", "http_500"), ("truncated", "incomplete_stream")]
)
def test_error_path(server, tmp_path, capsys, model, error):
    code, out = run(server, tmp_path, model, "2")
    assert code == 1
    level = json.loads(out.read_text())["levels"][0]
    assert level["summary"]["error_rate"] == 1
    assert level["summary"]["ttft_s"]["p50"] is None
    assert {r["error"] for r in level["requests"]} == {error}
    captured = capsys.readouterr()
    assert SENTINEL not in out.read_text() + captured.out + captured.err


def test_missing_variable(server, tmp_path, monkeypatch):
    monkeypatch.delenv(VARIABLE)
    with pytest.raises(SystemExit):
        run(server, tmp_path, "ok", "1")
    assert server.seen == []
