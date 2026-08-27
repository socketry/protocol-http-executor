# Design Overview

This guide explains how `protocol-http-executor` preserves HTTP request, response, streaming, error, and trailer semantics across an execution boundary.

## Execution Boundary

Thread and Ractor execution use the same worker and transport protocol. Only the mechanism which creates the isolated execution context differs. Keeping this boundary common allows a future fixed-size pool to dispatch the same per-request transport to an idle worker.

Each request receives three connected Unix socket pairs:

| Channel | Direction | Purpose |
|---|---|---|
| Control | Bidirectional | Request and response heads, interim responses, consumption mode, and cancellation. |
| Input | Caller to worker | Initial request-body chunks, request trailers, and upgraded-stream input. |
| Output | Worker to caller | Response-body chunks, response trailers, and post-head errors. |

Separating body traffic prevents a control reader from consuming body events and allows request input and response output to flow concurrently. Socket buffering provides bounded operating-system backpressure and integrates with the Ruby fiber scheduler.

## Request and Response Phases

``` mermaid
sequenceDiagram
	participant Caller
	participant Worker
	participant Application
	Caller->>Worker: Request head
	par Request input
		Caller->>Worker: Body chunks, trailers, EOF
	and Application execution
		Worker->>Application: Reconstructed request
		Application-->>Worker: Interim responses
		Worker-->>Caller: Interim responses
		Application->>Worker: Response
	end
	Worker->>Caller: Response head
	Caller->>Worker: Read or direct-stream mode
	Worker->>Caller: Body chunks, trailers, EOF
```

Request and response heads contain their initial header fields only. Trailer fields remain delayed until the corresponding body reaches EOF. Empty bodies are omitted so the application observes a normal `nil` body rather than a synthetic stream.

## Direct Duplex Streaming

A normal response body is consumed by reading chunks. A streamable response body can instead be called with a duplex stream. The caller then forwards data in both directions:

  - The input task completes any initial request body before reading upgraded-stream input.
  - The worker exposes both phases as one readable stream to the application.
  - Response output uses its own channel and can progress independently.

This ordering preserves the HTTP message boundary while still supporting protocols which take over the connection after the response head.

## Errors and Closure

Errors before the response head are reported on the control channel and cause the middleware call to fail. Errors after the response head are reported on the output channel and are raised when the response body is consumed.

Closing an unfinished response closes all transport channels and cancels caller-side forwarding tasks. Transport closure interrupts workers blocked on body IO. Applications which never yield or perform IO remain subject to the lifecycle limitations of their underlying thread or Ractor.
