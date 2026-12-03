"""Tests for scripts/lib/kube-guard.sh using a stub kubectl on PATH."""

import os
import subprocess
from pathlib import Path

import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
LIB = REPO_ROOT / "scripts" / "lib" / "kube-guard.sh"

KUBECONFIG = "./.kube/kind-config"
CONTEXT = "kind-afinf"

FORBIDDEN = [
    ["--context", "other"],
    ["--context=other"],
    ["--kubeconfig", "/home/u/.kube/config"],
    ["--kubeconfig=/home/u/.kube/config"],
    ["--cluster", "other"],
    ["--cluster=other"],
    ["--server", "https://evil.example"],
    ["--server=https://evil.example"],
    ["-s", "https://evil.example"],
    ["-s=https://evil.example"],
    ["-shttps://evil.example"],
    ["-As", "https://evil.example"],
    ["-AsURL"],
    ["-n", "--", "--server=https://evil.example"],
    ["proxy", "-w", "--", "--server=https://evil.example"],
]


@pytest.fixture
def env(tmp_path):
    bindir = tmp_path / "bin"
    bindir.mkdir()
    log = tmp_path / "calls.log"
    stub = bindir / "kubectl"
    stub.write_text('#!/bin/sh\nprintf "%s\\n" "$@" >> "$KUBECTL_LOG"\n')
    stub.chmod(0o755)
    e = dict(os.environ)
    e["PATH"] = f"{bindir}:{e['PATH']}"
    e["KUBECTL_LOG"] = str(log)
    return e, log


def run_guard(env, args):
    result = subprocess.run(
        ["bash", "-c", 'source "$1"; shift; guarded_kubectl "$@"', "_", str(LIB), *args],
        cwd=REPO_ROOT,
        env=env,
        capture_output=True,
        text=True,
    )
    return result


@pytest.mark.parametrize("extra", FORBIDDEN, ids=[" ".join(f) for f in FORBIDDEN])
def test_forbidden_flag_rejected(env, extra):
    e, log = env
    result = run_guard(e, [KUBECONFIG, CONTEXT, "get", "nodes", *extra])
    assert result.returncode != 0
    assert "kube-guard" in result.stderr
    assert not log.exists()


def test_normal_call_reaches_kubectl(env):
    e, log = env
    result = run_guard(e, [KUBECONFIG, CONTEXT, "get", "nodes"])
    assert result.returncode == 0, result.stderr
    assert log.read_text().split() == [
        "--kubeconfig",
        KUBECONFIG,
        "--context",
        CONTEXT,
        "get",
        "nodes",
    ]


def test_flags_after_double_dash_are_not_kubectl_flags(env):
    e, log = env
    result = run_guard(e, [KUBECONFIG, CONTEXT, "exec", "pod", "--", "curl", "-s", "x"])
    assert result.returncode == 0, result.stderr
    assert "curl" in log.read_text().split()


@pytest.mark.parametrize(
    "args",
    [
        ["-nkube-system", "get", "pods"],
        ["exec", "pod", "-it", "--", "sh"],
    ],
    ids=["attached namespace value", "boolean flags before --"],
)
def test_allowed_short_flags_reach_kubectl(env, args):
    e, log = env
    result = run_guard(e, [KUBECONFIG, CONTEXT, *args])
    assert result.returncode == 0, result.stderr
    assert log.read_text().split()[4:] == args
