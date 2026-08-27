# Rack Example

This example runs the same Rack application inline, in a thread per request, or in a Ractor per request.

The Rack application is defined directly in the conventional [config.ru](config.ru):

``` ruby
module RackApplication
	def self.call(environment)
		body = "Hello World from Rack!\n"
		return [200, {"content-type" => "text/plain"}, [body]]
	end
end

run RackApplication
```

Falcon discovers [config/serve.rb](config/serve.rb) first. This Protocol::HTTP middleware configuration parses `config.ru` using `Protocol::Rack::Adapter`, then installs the selected executor around the adapted Rack application.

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
