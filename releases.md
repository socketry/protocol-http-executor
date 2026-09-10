# Releases

## Unreleased

  - Use MessagePack serialization for threaded execution channels, avoiding application use of `Marshal`.
  - Add a Rack example using Falcon's `config/serve.rb`, Protocol::Rack, and Rack's opt-in Ractor support.
  - Add a Falcon integration example for Shopify's Ractor-safe Writebook experiment.

## v0.0.1

  - Add thread-per-request and Ruby head/4.1 Ractor-per-request HTTP execution.
  - Preserve streamed request and response bodies, interim responses, errors, protocols, peer addresses, and trailers across the execution boundary.
  - Use a full-duplex body socket with independent half-closure for request and response EOF.
  - Transfer socket descriptors into Ractors without copying socket objects.
  - Route errors on the control or body channel according to whether the response head has been sent.
