# Rack Example

This example runs the same Rack application inline, in a thread per request, or in a Ractor per request.

The application is defined in [application.rb](application.rb). The conventional [config.ru](config.ru) only exposes it to Rack-compatible servers:

``` ruby
require_relative "application"

run RackApplication
```

Falcon discovers [config/serve.rb](config/serve.rb) instead. This is a Protocol::HTTP middleware configuration which loads `RackApplication` directly, adapts it using `Protocol::Rack::Adapter`, and installs the selected executor without loading `config.ru`.

## Running the Server

Change into the example directory and select the execution backend with `BACKEND`:

``` bash
$ cd examples/rack
$ BACKEND=Inline bundle exec falcon serve --bind http://127.0.0.1:9292 --count 1
$ BACKEND=Threaded bundle exec falcon serve --bind http://127.0.0.1:9292 --count 1
$ BACKEND=Ractored bundle exec falcon serve --bind http://127.0.0.1:9292 --count 1
```

`Inline` is the default backend. Once the server is running:

``` bash
$ curl http://127.0.0.1:9292/hello
Hello World from Rack at /hello!
```

## Ractor Compatibility

Rack's opt-in `rack/ractorize` feature makes Rack's global state shareable with worker Ractors. The Ractored configuration loads that feature, makes Protocol::Rack's hop-header list and the adapted Rack application shareable, and then passes the application to `Protocol::HTTP::Executor::Ractored`.

The project currently uses Rack directly from its GitHub repository because `rack/ractorize` is newer than the latest released Rack version.
