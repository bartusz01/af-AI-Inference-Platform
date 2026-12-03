# Benchmarking

`afbench` (in `harness/`) sends streaming chat completions to an OpenAI-compatible endpoint at
rising concurrency and reports latency and throughput.

## Run it

From the repo root, Python 3.11+. The editable install (`-e`) is required: the prompt sets are read
from `harness/data/`.

```bash
python -m venv harness/.venv && . harness/.venv/bin/activate
pip install -r harness/requirements.txt
pip install --no-deps -e harness
```

In a second terminal, port-forward the gateway (kind shown; fill in the Service name and port):

```bash
kubectl --kubeconfig ./.kube/kind-config --context kind-afinf \
  -n inference port-forward svc/<gateway-service> 8080:<port>
```

Then load the key without echoing it or putting it in shell history, and run:

```bash
read -rs GATEWAY_API_KEY && export GATEWAY_API_KEY
python -m afbench run --base-url http://127.0.0.1:8080 --api-key-env GATEWAY_API_KEY \
  --concurrency 1,2,4,8 --requests-per-level 20 --prompt-set short --max-tokens 128 \
  --out harness/results/kind-short.json
unset GATEWAY_API_KEY
```

Optional flags: `--model` (default `qwen2.5-1.5b-instruct`), `--seed` (42), `--timeout` (300 s
without progress). `--base-url` may end in `/v1`. Proxy environment variables are ignored.

Output: `<name>.json` (every request) and `<name>.md` (the table), rewritten after each level.
`harness/results/` is git-ignored. See `harness/examples/` for the format. The exit code is 1 if any
level had no successful request.

If the gateway rate limit rejects requests, they show up as errors (for example `http_429` or
`http_503`), and you are then measuring the limit, not the model.

## Metrics

| Metric | Meaning |
|---|---|
| TTFT | Time from sending the request to the first content chunk. Includes queueing and prompt processing. |
| Total latency | Time from sending the request to the end of the stream. |
| Inter-token latency | Gap between consecutive content chunks, pooled over all requests of a level. A chunk can hold more than one token. |
| p50 / p95 / p99 | Median and tail values, linearly interpolated. |
| Tokens/s per request | Output tokens divided by total latency (TTFT included), averaged over requests. What one user sees. |
| Aggregate tokens/s | Output tokens of a level divided by its wall time. What the server delivers. |
| Error rate | Failed requests divided by measured requests. |
| Token count | `usage`: from the server's `usage` field. `chunks`: counted content chunks, an approximation. |

Latency and token figures cover successful requests only, so read them together with the error rate.
Error codes: `http_<status>`, an `httpx` exception name, `stream_error`, `invalid_response`,
`incomplete_stream` (no `[DONE]`) and `no_content`.

As concurrency grows, expect aggregate tokens/s to level off while TTFT and total latency keep
rising. That point is the useful capacity of the setup.

## CPU numbers do not predict GPU numbers

- GPUs have far more memory bandwidth and parallel compute, which usually limit token generation on
  a CPU.
- GPU serving setups (for example vLLM or SGLang) batch many requests continuously and are tuned
  differently, so the shape of the throughput curve differs, not only its scale.
- kind on the Mac (arm64) and AKS (amd64) use different CPUs, so do not mix their numbers either.

Use these results to compare configurations on the same hardware, and to learn the method.

## Warm-up and noise

- Each level starts with one warm-up request that is stored in the JSON but left out of the figures.
  It warms one server slot only, so higher levels can still pay some first-use cost.
- Prompts are used in file order, from the start at every level, with a fixed seed and temperature 0.
  This makes runs comparable, not identical.
- Prompts repeat (8 short, 4 long). llama.cpp can cache prompts, which lowers TTFT for repeats and
  later levels. Compare runs made the same way, from the same server state (for example a restart).
- With 20 requests, p95 and p99 are close to the slowest request. Use more requests before drawing
  conclusions about the tail.
- The Mac and the VM both have noisy neighbours. Close other heavy applications, run at least three
  times, and report the spread, not the best run.
- Output length affects total latency. Keep `--max-tokens` and the prompt set equal when comparing.
- `port-forward` adds overhead and can itself become a limit.
- The load is closed-loop: a new request starts only when one finishes. It does not simulate a fixed
  arrival rate.
