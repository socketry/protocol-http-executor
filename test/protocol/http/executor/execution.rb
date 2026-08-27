# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"
require "sus/fixtures/async"

module ExecutorExecutionFixtures
	class Channel
		def initialize(messages = [])
			@messages = messages
			@writes = []
		end
		
		def read
			@messages.shift
		end
		
		def write(type, payload = nil)
			@writes << [type, payload]
		end
		
		def close
			@closed = true
		end
		
		def closed?
			@closed
		end
		
		attr :writes
	end
	
	class Endpoint
		def initialize(messages)
			@control = Channel.new(messages)
			@body = Channel.new
		end
		
		attr :control
		attr :body
		
		def close
			@control.close
			@body.close
		end
		
		def closed?
			@control.closed? && @body.closed?
		end
	end
end

describe Protocol::HTTP::Executor::Execution do
	include Sus::Fixtures::Async::ReactorContext
	
	it "rejects unexpected control events" do
		endpoint = ExecutorExecutionFixtures::Endpoint.new([[:unexpected, nil]])
		request = Protocol::HTTP::Request["GET", "/"]
		execution = subject.new(endpoint, Object.new, request, Async::Task.current)
		
		expect do
			execution.call
		end.to raise_exception(Protocol::HTTP::Executor::ClosedError, message: be =~ /Unexpected control event/)
		
		expect(endpoint).to be(:closed?)
		expect(endpoint.control.writes.map(&:first)).to be == [:request, :cancel]
	end
end
