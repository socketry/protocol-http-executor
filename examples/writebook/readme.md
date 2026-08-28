# Writebook Example

This example runs Shopify's Ractor-safe Writebook experiment using Falcon and `protocol-http-executor`.

The Writebook application and its patched Rails dependency remain in their upstream repository. This directory supplies a composed bundle and Falcon `config/serve.rb`, so the experiment can be run without modifying the Writebook checkout.

## Setup

The experiment requires Ruby head/4.1.

From the `protocol-http-executor` repository:

``` bash
$ git clone --branch ec-ractor-safe https://github.com/Shopify/writebook.git external/writebook
$ export EXECUTOR_ROOT="$PWD"
$ export WRITEBOOK_PATH="$PWD/external/writebook"
$ export BUNDLE_GEMFILE="$PWD/examples/writebook/gems.rb"
$ cp "$WRITEBOOK_PATH/Gemfile.lock" "$EXECUTOR_ROOT/examples/writebook/gems.locked"
$ bundle install
```

Seeding the composed bundle with Writebook's lockfile preserves the dependency versions used by its Ractor patches. The composed bundle omits Kino because Falcon provides the HTTP server for this example.

Prepare the production assets and database from the Writebook checkout:

``` bash
$ cd "$WRITEBOOK_PATH"
$ RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 DISABLE_SSL=1 bin/rails assets:precompile
$ RAILS_ENV=production DISABLE_DATABASE_ENVIRONMENT_CHECK=1 bin/rails db:reset
```

## Running Falcon

Run Falcon from this example directory so it discovers [config/serve.rb](config/serve.rb):

``` bash
$ cd "$EXECUTOR_ROOT/examples/writebook"
$ BACKEND=Inline bundle exec falcon serve --bind http://127.0.0.1:3998 --count 1
$ BACKEND=Threaded bundle exec falcon serve --bind http://127.0.0.1:3998 --count 1
$ BACKEND=Ractored bundle exec falcon serve --bind http://127.0.0.1:3998 --count 1
```

`Ractored` is the default backend. Once the server is ready:

``` bash
$ curl http://127.0.0.1:3998/up
```

The configuration loads and ractorizes the application on the main Ractor. `Protocol::Rack::Adapter` is then installed inside the executor boundary, so each worker reconstructs a normal Rack environment from the transported `Protocol::HTTP::Request`. Writebook's existing patches dispatch database and other Ractor-unsafe operations back to the main Ractor.

## Running the Writebook Probe

With a server running, the upstream latency probe exercises `/up`, `/first_run`, `POST /first_run`, and the authenticated `/` endpoint:

``` bash
$ cd "$WRITEBOOK_PATH"
$ MODE=falcon-ractored PORT=3998 bundle exec ruby script/latency_probe.rb
```

The client latency and response validation results are applicable. The upstream `x-rz-*` timing breakdown is produced by Writebook's own Rack bridge and is not currently emitted by `protocol-http-executor`.

## Execution Model

The current `Protocol::HTTP::Executor::Ractored` implementation creates one Ractor per request. Shopify's Writebook bridge now defaults to a persistent Ractor pool, and its Kino memory-saturation benchmark also uses persistent workers. Therefore this example is suitable for compatibility and per-request overhead testing, but it is not an apples-to-apples replacement for the pooled memory-saturation benchmark.
