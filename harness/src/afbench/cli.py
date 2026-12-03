"""Command line: python -m afbench run ..."""

import argparse
import os
from datetime import datetime, timezone
from pathlib import Path

import httpx

from afbench import __version__, report, runner


def _positive(text):
    value = int(text)
    if value < 1:
        raise argparse.ArgumentTypeError("must be 1 or more")
    return value


def _levels(text):
    return [_positive(part) for part in text.split(",")]


def _json_path(text):
    path = Path(text)
    if path.suffix != ".json":
        raise argparse.ArgumentTypeError("must end in .json")
    return path


def _base_url(text):
    try:
        url = httpx.URL(text)
    except httpx.InvalidURL:
        raise argparse.ArgumentTypeError("not a valid URL") from None
    # the URL is stored in the result, so it must not be able to carry credentials
    if url.scheme not in ("http", "https") or not url.host or url.userinfo or url.query:
        raise argparse.ArgumentTypeError("use http(s)://host[:port][/path], no credentials/query")
    return text


def build_parser():
    parser = argparse.ArgumentParser(prog="afbench")
    commands = parser.add_subparsers(dest="command", required=True)
    # keep abbreviations on: a mistaken `--api-key <value>` is then read as a name, never echoed
    run = commands.add_parser("run")
    run.add_argument("--base-url", required=True, type=_base_url)
    run.add_argument("--api-key-env", required=True, help="NAME of the variable holding the key")
    run.add_argument("--concurrency", type=_levels, default=[1, 2, 4, 8])
    run.add_argument("--requests-per-level", type=_positive, default=20)
    run.add_argument("--prompt-set", choices=["short", "long"], default="short")
    run.add_argument("--max-tokens", type=_positive, default=128)
    run.add_argument("--out", required=True, type=_json_path)
    run.add_argument("--model", default="qwen2.5-1.5b-instruct")
    run.add_argument("--seed", type=int, default=42)
    run.add_argument("--timeout", type=float, default=300.0, help="seconds without progress")
    return parser


def main(argv=None):
    parser = build_parser()
    args = parser.parse_args(argv)
    key = os.environ.get(args.api_key_env, "").strip()
    # Neither message echoes the argument: someone may pass the key itself by mistake.
    if not key:
        parser.error("the variable named by --api-key-env is unset or empty")
    if not (key.isascii() and key.isprintable()):
        parser.error("the API key contains characters that are not allowed in a header")

    prompts = runner.load_prompts(args.prompt_set)
    config = {
        "base_url": args.base_url,
        "model": args.model,
        "concurrency": args.concurrency,
        "requests_per_level": args.requests_per_level,
        "prompt_set": args.prompt_set,
        "max_tokens": args.max_tokens,
        "seed": args.seed,
        "timeout_s": args.timeout,
    }
    result = {
        "afbench_version": __version__,
        "started_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "config": config,
        "levels": [],
    }
    for concurrency in args.concurrency:
        print(f"concurrency {concurrency} ...", flush=True)
        result["levels"].append(runner.run_level(key, concurrency, prompts, config))
        # written after every level, so an interrupted run keeps the finished ones
        report.write(result, args.out)

    print(report.markdown(result))
    # exit 1 if any level had no successful request
    failed = any(lv["summary"]["errors"] == lv["summary"]["requests"] for lv in result["levels"])
    return 1 if failed else 0
