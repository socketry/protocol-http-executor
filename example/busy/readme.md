# Busy Example

This example compares inline, thread-per-request, and Ractor-per-request execution of the same `Protocol::HTTP` application under CPU-bound, I/O-bound, and mixed workloads.

## Running the Server

Select the execution mode with the first argument:

``` bash
$ bundle exec ruby example/busy/serve.rb inline
$ bundle exec ruby example/busy/serve.rb threaded
$ bundle exec ruby example/busy/serve.rb ractored
```

The server listens on `http://127.0.0.1:9292` by default. The `/busy` endpoint accepts the number of CPU-loop iterations and the simulated I/O delay in milliseconds:

``` bash
$ curl 'http://127.0.0.1:9292/busy?cpu=2000000&io=50'
cpu=2000000 io=50.0 result=1673876544
```

`BUSY_CPU` and `BUSY_IO` set the defaults used when a query parameter is omitted. `BUSY_ENDPOINT` changes the listening endpoint:

``` bash
$ BUSY_ENDPOINT=http://127.0.0.1:8080 BUSY_CPU=4000000 BUSY_IO=25 bundle exec ruby example/busy/serve.rb ractored
```

`inline` invokes the application in the server's reactor. `threaded` wraps it with `Protocol::HTTP::Executor::Threaded`, and `ractored` wraps it with `Protocol::HTTP::Executor::Ractored`.

## Benchmark

The benchmark starts each mode in turn and compares three workloads:

  - CPU: CPU work with no I/O delay.
  - I/O: I/O delay with no CPU work.
  - Mixed: the same CPU work followed by the same I/O delay.

It warms up each workload, sends the same number of requests at the same concurrency, validates every response, and prints a Markdown table:

``` bash
$ bundle exec ruby example/busy/benchmark.rb
```

The defaults are 120 requests, concurrency 12, 2,000,000 CPU-loop iterations, and 50 milliseconds of I/O delay. They can be changed with `BUSY_REQUESTS`, `BUSY_CONCURRENCY`, `BUSY_CPU`, and `BUSY_IO`.

## Results

These results were measured on August 27, 2026 using:

  - Apple M4 Pro with 12 cores (8 performance and 4 efficiency) and 48 GB memory.
  - macOS 26.6.2.
  - Ruby 4.0.6 (`ruby 4.0.6 (2026-07-14 revision 03b6d3f889) +PRISM [arm64-darwin25]`).
  - 120 requests at concurrency 12, with 2,000,000 CPU iterations and 50 milliseconds of simulated I/O.

| Workload | Mode | Requests/second | Mean latency | p95 latency |
|---|---|---:|---:|---:|
| CPU | inline | 19.04 | 505.23 ms | 839.76 ms |
| I/O | inline | 229.34 | 52.12 ms | 53.58 ms |
| Mixed | inline | 18.93 | 540.92 ms | 1097.04 ms |
| CPU | threaded | 18.77 | 590.45 ms | 796.11 ms |
| I/O | threaded | 228.65 | 52.27 ms | 53.80 ms |
| Mixed | threaded | 18.04 | 633.74 ms | 1061.46 ms |
| CPU | ractored | 129.69 | 84.61 ms | 124.68 ms |
| I/O | ractored | 224.18 | 53.26 ms | 56.32 ms |
| Mixed | ractored | 102.69 | 113.22 ms | 127.81 ms |

The Ractor-per-request mode delivered about 6.8 times the inline CPU throughput and 5.4 times the inline mixed-workload throughput on this machine. Thread-per-request did not increase CPU throughput because Ruby code still contends on the GVL. For the I/O-only workload, inline execution was marginally faster because `sleep` already cooperates with the fiber scheduler and does not need an execution boundary.

These numbers measure the current per-request executors, including thread or Ractor creation and semantic transport overhead. They are not measurements of a future persistent worker pool.
