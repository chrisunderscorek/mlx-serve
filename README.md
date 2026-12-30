# Overlapping DeepSeek V4.1 prefill on three Macs

**How long do I wait after sending a long document?** In one 16,440-token example, both runs found the right dispatch code. The complete answer arrived in **47.499 seconds with overlap**, down from **67.730 seconds with serial execution**.

This is a follow-up experiment. Both schedules used the same local build with two direct pipeline workers. The results measure the extra effect of overlapping prompt chunks. They cannot establish a speedup over upstream mlx-serve or a benefit from the two-worker feature alone.

![Six launches comparing prompt throughput and time to the first streamed token](prefill-comparison.png)

## User story

I have three MacBook Pros, two cables and a model too large to keep in memory on any one machine. When I send a document, I want the Macs to share the work so I can start reading sooner. If I cancel, I want the next request to start with consistent state. If a worker disappears, I want a clear failure without repeating any tool calls.

## What changed

**A · Serial.** The host waits for the last worker to return each chunk before it starts the next one.

**B · Overlap.** For intermediate text chunks, the host can start the next chunk on worker 1 while worker 2 finishes the previous one. The host collects both tensors of that reply before sending another chunk to worker 2. Only one reply can be outstanding.

The experiment requires two independent host links and a second worker that owns the final layer. Neither schedule uses a worker-to-worker link. A two-Mac pair cannot use this optimization. Decode, final logits, snapshots and image inputs stay synchronous. The experimental code and switch are local to this build.

## Results

At about 8.8k input tokens, eight output tokens were ready **9.510 seconds sooner**. For the 16,223-token coding prompt, the first streamed token arrived **22.732 seconds sooner**. That token can be reasoning text. The separate answer checks below explain why this distinction matters.

| Metric | A · serial | B · overlap | Change |
| --- | ---: | ---: | ---: |
| Prefill, 8,787–8,788 input tokens | 282.8 tok/s | 407.5 tok/s | +44.1% |
| Unseen prefill, about 6,871 tokens | 262.2 tok/s | 377.6 tok/s | +44.0% |
| Server duration, 8,787–8,788 in and 8 out | 31.616 s | 22.106 s | −30.1% |
| First streamed token, 16,223 in | 94.614 s | 71.882 s | −24.0% |
| Prefill, 16,223 in | 171 tok/s | 226 tok/s | +32.2% |
| Decode, 16,223 in | 15.3 tok/s | 15.3 tok/s | 0.0% |
| Short decode test | 19.9 tok/s | 19.7 tok/s | −1.0% |
| First streamed token, short test | 958 ms | 967 ms | +9 ms |

The throughput improvement applies to prompt processing. Short-request latency and decode did not improve in these samples. Three launches per schedule on one cluster give limited evidence for small differences. The measured ranges for short-request latency overlap. A throughput increase of 44% corresponds to about 31% less time for the same prompt work.

### All six launches

The prefill, unseen and short decode columns give the median of three measured requests per launch, after warmup. Server seconds are the corresponding median for the eight-token reply from the host log. Each 16k column uses one coding request per launch. The table above uses medians across the three launches for each schedule.

| Launch | Prefill tok/s | Unseen tok/s | Server s | Short decode tok/s | 16k first token s | 16k decode tok/s |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 · A | 282.4 | 263.5 | 31.640 | 20.0 | 94.614 | 13.6 |
| 2 · B | 405.9 | 382.1 | 22.275 | 18.8 | 71.882 | 13.5 |
| 3 · A | 282.8 | 260.5 | 31.616 | 19.7 | 94.275 | 15.3 |
| 4 · B | 408.3 | 377.5 | 22.065 | 19.7 | 72.244 | 15.3 |
| 5 · B | 407.5 | 377.6 | 22.106 | 19.8 | 71.835 | 15.3 |
| 6 · A | 282.9 | 262.2 | 31.574 | 19.9 | 99.008 | 15.6 |

## Test conditions

- One M5 Max host and two M4 Max workers, each with 128 GiB and macOS 27.3.1, on AC power. Two direct Thunderbolt 5 links with separate RDMA pairs. Both ports reported a negotiated rate of 80 Gb/s.
- Each Mac held `ddalcu/DeepSeek-V4.1-Flash-1214-MLX-Serve-Lossless`. The configuration and weight inventories matched. We did not hash every model byte.
- The host processed layers 0–1 and 14–19. Worker 1 processed 2–13 and kept its experts in RAM. Worker 2 processed 20–39 and streamed experts from its local SSD. Each worker had an 84 GiB budget for routed experts. Other weights, caches and working memory were extra.
- We used one ReleaseFast CLI built with Zig 0.17.1 and `-Dunits=true` on [upstream 7348f6bf5551](https://github.com/ddalcu/mlx-serve/commit/7348f6bf5551) plus local patches. The binary reported `26.12.6 (source 7348f6bf5551-dirty) (fast)`. Its SHA-256 was `235a0a006525f493f4ca3ea8150f02a912668b4b8489c1543e7a5ccbb7163ce3`.
- Both schedules used `--warmup-full`, `--prefill-chunk 1024`, `MLX_SERVE_DSV41_HEAD8=0` and no KV quantization. Only B enabled `MLX_SERVE_DIAG=dsv41-overlap`.
- We ran `tests/bench.sh --url` with llmprobe 0.6.21, seed `overlap-7348`, `--rungs 16k`, greedy sampling, thinking enabled and concurrency one. Each launch used a fresh cluster in the same session. Compare only runs with the same settings.
- Each measured 8.8k prompt on B had eight early starts and eight deferred replies. A had zero of each. These counts confirm the order of submissions on the host. We did not trace simultaneous GPU execution.

## Did the model answer correctly?

**The coding benchmark flagged a missing marker in all six launches.** It checks the visible answer for `RETRY_BUDGET_MS` or `7413`. A replay of the seeded prompt matched the recorded 59,896 bytes and 16,223 tokens. We ran these diagnostics separately from the timing runs.

| Reasoning | Output budget | Visible answer in both schedules | Outcome |
| --- | ---: | --- | --- |
| Medium | 192 | 0 characters | Reasoning filled the available budget |
| Medium | 1,024 | 0 characters | Same outcome with 16,222 prompt tokens reused |
| Off | 192 | 672 identical characters | Both the name and value appeared |

With reasoning off, the template used 16,197 input tokens. Both visible answers had the same SHA-256 digest. All six diagnostic replays reached the output limit. We verified the marker only. A complete code solution remains unverified.

**Independent retrieval check.** We placed a dispatch code among inventory records in a separate 16,440-token prompt. Both schedules returned exactly `739251` and then answered an unrelated request correctly. B started 15 chunks early and collected 15 deferred replies. The 20.231-second saving at the top of this report comes from that single A/B example.

## Consistency and failure handling

Data consistency takes priority over availability. A partial reply leaves the message boundary uncertain, so the host retires the group. It never automatically replays requests or tool calls.

- The schedules produced identical results at 1,025 and 2,051 input tokens. B made zero and one early submissions respectively. We also confirmed 17 reused tokens when extending an exact raw prefix.
- Cancelling after an early submission stopped prefill. The next request returned `RIVER` on the same cluster.
- Stopping either worker process during an outstanding reply identified the lost rank. The stream failed with `DistWorkerLeft` and all three test processes exited. A fresh launch restored service.
- We simulated a partial reply. A cable pull during overlap and an RDMA stall with healthy control sockets remain untested. We cannot give an end-to-end timeout guarantee.

## Checks on the experimental build

| Check on the M5 Max host | Result |
| --- | --- |
| Zig check, strict lint and ReleaseFast with units | 28/28, 2/2 and 36/36 build steps succeeded. CLI help and version passed. |
| Regular Zig suite | All 68 steps passed. 7,743 tests passed, 517 skipped, 0 failed. |
| DeepSeek V4.1 filter | 458 passed, 54 skipped, 0 failed. |
| Tool traffic replay with `-Dslow-tests` | 69/69 passed. The slow flag applied to this filter only. |
| Swift app tests | 4,668 XCTest cases including 49 skipped, 0 failures. All 24 Swift Testing cases passed. |
| JACCL fake transport | Patch applied cleanly, 17/17 passed. |
| Long and Engram tiny fixtures | 38/38 each. Exactly matching first-token and resumed logits, including the ordering and abandoned-chunk controls. |
| Filtered checks | Partial reply 89/89, watcher 22/22, dist 126/126 and star 84/84. The filtered groups overlap. |

These checks apply to the experimental build described above. We did not run this full pack on a single Mac, benchmark a two-Mac pair or test other models in this experiment.

## Sources and review

- The six measurements and answer checks above come from our own three-Mac experiment. [Upstream discussion #2175](https://github.com/ddalcu/mlx-serve/issues/2175) gives the project context.
- Apple Machine Learning Research's [Local and Distributed Large LLM Inference with MLX and RDMA on Mac Studio](https://machinelearning.apple.com/research/mlx-distributed-inference) provided background on distributed inference.
- xAI Grok 4.7 (xhigh requested) raised receive-buffer lifetime and chunk boundaries. `ddalcu/DeepSeek-V4.1-Flash-1214-MLX-Serve-Lossless` raised partial replies, cancellation, snapshots and stalls with healthy TCP. Both reviewed the design question only. Neither inspected the patch or independently verified the measurements.

*Life is for sharing.*
