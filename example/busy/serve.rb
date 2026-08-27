#!/usr/bin/env ruby
# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "async"
require "async/http/endpoint"
require "async/http/server"
require "protocol/http/executor"

require_relative "application"

mode = ARGV.fetch(0, ENV.fetch("BUSY_MODE", "inline"))

application = case mode
when "inline"
	Busy
when "threaded"
	Protocol::HTTP::Executor::Threaded.new(Busy)
when "ractored"
	Protocol::HTTP::Executor::Ractored.new(Busy)
else
	raise ArgumentError, "Unknown execution mode: #{mode.inspect}!"
end

endpoint = Async::HTTP::Endpoint.parse(ENV.fetch("BUSY_ENDPOINT", "http://127.0.0.1:9292"))
server = Async::HTTP::Server.new(application, endpoint)

$stderr.puts "Serving #{endpoint} using #{mode} execution."

Sync do
	server.run.wait
end
