# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"

require_relative "../application"

backend = ENV.fetch("BACKEND", "Inline")

application = case backend
when "Inline"
	Busy
when "Threaded"
	Protocol::HTTP::Executor::Threaded.new(Busy)
when "Ractored"
	Protocol::HTTP::Executor::Ractored.new(Busy)
else
	raise ArgumentError, "Unknown BACKEND: #{backend.inspect}!"
end

run application
