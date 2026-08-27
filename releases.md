# Releases

## Unreleased

  - Add a benchmark example comparing inline, threaded, and Ractored execution for CPU-bound, I/O-bound, and mixed workloads.
  - Add thread-per-request and Ruby head/4.1 Ractor-per-request HTTP execution.
  - Preserve streamed request and response bodies, interim responses, errors, protocols, peer addresses, and trailers across the execution boundary.
  - Use a full-duplex body socket with independent half-closure for request and response EOF.
  - Transfer socket descriptors into Ractors without copying socket objects.
  - Route errors on the control or body channel according to whether the response head has been sent.
