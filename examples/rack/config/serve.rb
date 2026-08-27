# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"
require "protocol/rack"

backend = ENV.fetch("BACKEND", "Inline")
rackup_path = File.expand_path("../config.ru", __dir__)
rack_application = Protocol::Rack::Adapter.new(Protocol::Rack::Adapter.parse_file(rackup_path))

# Bridge the Protocol::HTTP middleware lifecycle to the Rack application:
def rack_application.close
	RackApplication.close
end

application = case backend
when "Inline"
	rack_application
when "Threaded"
	Protocol::HTTP::Executor::Threaded.new(rack_application)
when "Ractored"
	require "rack/ractorize"
	
	Ractor.make_shareable(Protocol::Rack::Response::HOP_HEADERS)
	Ractor.make_shareable(rack_application)
	Protocol::HTTP::Executor::Ractored.new(rack_application)
else
	raise ArgumentError, "Unknown BACKEND: #{backend.inspect}!"
end

run application
