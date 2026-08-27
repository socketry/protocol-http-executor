# Busy Example

This example compares inline, thread-per-request, and Ractor-per-request execution of the same `Protocol::HTTP` application under CPU-bound, I/O-bound, and mixed workloads.

## Running the Server

Change into the example directory and select the execution backend with `BACKEND`:

``` bash
$ cd examples/busy
$ BACKEND=Inline bundle exec falcon serve --bind http://127.0.0.1:9292 --count 1
$ BACKEND=Threaded bundle exec falcon serve --bind http://127.0.0.1:9292 --count 1
$ BACKEND=Ractored bundle exec falcon serve --bind http://127.0.0.1:9292 --count 1
$ BACKEND=Inline bundle exec falcon serve --bind http://127.0.0.1:9292
```

Falcon discovers [config/serve.rb](config/serve.rb), which installs the selected executor around the application. `Inline` is the default backend.

The first three commands deliberately use one Falcon process so that the executor is the only source of parallelism. The final command omits `--count 1`, allowing Falcon to use its normal multi-process configuration for comparison.

The server listens on `http://127.0.0.1:9292` by default. The `/busy` endpoint accepts the number of CPU-loop iterations and the simulated I/O delay in milliseconds:

``` bash
$ curl 'http://127.0.0.1:9292/busy?cpu=2000000&io=50'
cpu=2000000 io=50.0 result=1673876544
```

`BUSY_CPU` and `BUSY_IO` set the defaults used when a query parameter is omitted:

``` bash
$ BACKEND=Ractored BUSY_CPU=4000000 BUSY_IO=25 bundle exec falcon serve --bind http://127.0.0.1:8080 --count 1
```

`Inline` invokes the application in Falcon's reactor. `Threaded` wraps it with `Protocol::HTTP::Executor::Threaded`, and `Ractored` wraps it with `Protocol::HTTP::Executor::Ractored`.

## Benchmark

The benchmark compares four Falcon configurations: one process using each backend, plus the `Inline` backend using one process per available processor. In particular, this compares `Ractored --count 1` against multi-process `Inline`. It starts `falcon serve --no-restart` with the appropriate `--count` and compares three workloads:

  - CPU: CPU work with no I/O delay.
  - I/O: I/O delay with no CPU work.
  - Mixed: the same CPU work followed by the same I/O delay.

It warms up each workload, sends the same number of requests at the same concurrency, validates every response, and prints a Markdown table:

``` bash
$ bundle exec ruby benchmark.rb
```

The defaults are 120 requests, concurrency 12, 2,000,000 CPU-loop iterations, 50 milliseconds of I/O delay, and one inline process per available processor. They can be changed with `BUSY_REQUESTS`, `BUSY_CONCURRENCY`, `BUSY_CPU`, `BUSY_IO`, and `BUSY_PROCESSES`.

## Results

These results were measured on August 27, 2026 using:

  - Apple M4 Pro with 12 cores (8 performance and 4 efficiency) and 48 GB memory.
  - macOS 26.6.2.
  - Ruby 4.0.6 (`ruby 4.0.6 (2026-07-14 revision 03b6d3f889) +PRISM [arm64-darwin25]`).
  - 120 requests at concurrency 12, with 2,000,000 CPU iterations, 50 milliseconds of simulated I/O, and 12 processes for multi-process `Inline`.

| Workload | Backend | Processes | Requests/second | Mean latency | p95 latency |
|---|---|---:|---:|---:|---:|
| CPU | Inline | 1 | 19.34 | 497.50 ms | 827.41 ms |
| I/O | Inline | 1 | 230.73 | 51.90 ms | 53.85 ms |
| Mixed | Inline | 1 | 19.05 | 543.16 ms | 1097.03 ms |
| CPU | Threaded | 1 | 19.12 | 587.06 ms | 943.12 ms |
| I/O | Threaded | 1 | 224.99 | 52.83 ms | 54.90 ms |
| Mixed | Threaded | 1 | 18.83 | 614.27 ms | 1004.69 ms |
| CPU | Ractored | 1 | 147.42 | 77.90 ms | 117.77 ms |
| I/O | Ractored | 1 | 228.25 | 52.44 ms | 55.36 ms |
| Mixed | Ractored | 1 | 104.28 | 111.83 ms | 120.96 ms |
| CPU | Inline | 12 | 158.53 | 71.57 ms | 88.82 ms |
| I/O | Inline | 12 | 229.07 | 52.18 ms | 54.70 ms |
| Mixed | Inline | 12 | 102.88 | 113.40 ms | 126.72 ms |

For CPU-only work, single-process `Ractored` delivered 7.6 times the throughput of single-process `Inline`; 12-process `Inline` was another 7.5% faster. For the mixed workload, single-process `Ractored` and 12-process `Inline` were effectively equal. I/O-only throughput was also effectively equal across all configurations because the simulated wait already cooperates with Ruby's fiber scheduler. `Threaded` did not improve CPU throughput because Ruby code still contends on the GVL.

These numbers measure the current per-request executors, including thread or Ractor creation and semantic transport overhead. They are not measurements of a future persistent worker pool.
