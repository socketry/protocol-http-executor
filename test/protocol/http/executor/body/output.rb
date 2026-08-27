# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"

module ExecutorBodyOutputFixtures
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
		
		attr :writes
	end
	
	class Task
		def cancel
			@cancelled = true
		end
		
		def cancelled?
			@cancelled
		end
	end
	
	class Execution
		def initialize(messages = [])
			@control = Channel.new
			@body = Channel.new(messages)
			@task = Task.new
		end
		
		attr :control
		attr :body
		attr :task
		attr :cancelled
		
		def close_input
			@input_closed = true
		end
		
		def input_closed?
			@input_closed
		end
		
		def stream_input(stream)
			@task
		end
		
		def finish
			@finished = true
		end
		
		def finished?
			@finished
		end
		
		def cancel(error = nil)
			@cancelled = error || true
		end
	end
	
	class Stream
		def initialize(fail: false)
			@fail = fail
			@output = +""
		end
		
		def write(chunk)
			raise "stream write failed" if @fail
			
			@output << chunk
		end
		
		def flush
		end
		
		def close(error = nil)
			@closed = true
			@error = error
		end
		
		attr :output
		attr :error
		
		def closed?
			@closed
		end
	end
end

describe Protocol::HTTP::Executor::Body::Output do
	it "reads trailers and completes on directional EOF" do
		execution = ExecutorBodyOutputFixtures::Execution.new([
			[:trailers, [["etag", "response-tag"]]],
			nil,
		])
		headers = Protocol::HTTP::Headers.new
		body = subject.new(execution, headers, length: 5, stream: false)
		
		expect(body.length).to be == 5
		expect(body).not.to be(:stream?)
		expect(body).not.to be(:empty?)
		expect(body.read).to be_nil
		expect(body).to be(:empty?)
		expect(execution).to be(:input_closed?)
		expect(execution).to be(:finished?)
		expect(headers.trailer.to_a).to be == [["etag", "response-tag"]]
	end
	
	it "uses the readable fallback for a non-streaming body" do
		execution = ExecutorBodyOutputFixtures::Execution.new([[:chunk, "hello"], nil])
		body = subject.new(execution, Protocol::HTTP::Headers.new, length: 5, stream: false)
		stream = ExecutorBodyOutputFixtures::Stream.new
		
		body.call(stream)
		
		expect(stream.output).to be == "hello"
		expect(stream).to be(:closed?)
	end
	
	it "cancels direct streaming when its output fails" do
		execution = ExecutorBodyOutputFixtures::Execution.new([[:chunk, "hello"]])
		body = subject.new(execution, Protocol::HTTP::Headers.new, length: nil, stream: true)
		stream = ExecutorBodyOutputFixtures::Stream.new(fail: true)
		
		expect do
			body.call(stream)
		end.to raise_exception(RuntimeError, message: be =~ /stream write failed/)
		
		expect(execution.cancelled).to be_a(RuntimeError)
		expect(execution.task).to be(:cancelled?)
		expect(stream).to be(:closed?)
		expect(stream.error).to be_a(RuntimeError)
	end
	
	it "rejects changing consumption modes" do
		execution = ExecutorBodyOutputFixtures::Execution.new([[:chunk, "hello"]])
		body = subject.new(execution, Protocol::HTTP::Headers.new, length: nil, stream: true)
		
		expect(body.read).to be == "hello"
		expect do
			body.call(ExecutorBodyOutputFixtures::Stream.new)
		end.to raise_exception(IOError, message: be =~ /already being consumed/)
	ensure
		body&.close
	end
	
	it "rejects unexpected output events" do
		execution = ExecutorBodyOutputFixtures::Execution.new([[:unexpected, nil]])
		body = subject.new(execution, Protocol::HTTP::Headers.new, length: nil, stream: false)
		
		expect do
			body.read
		end.to raise_exception(Protocol::HTTP::Executor::ClosedError, message: be =~ /Unexpected output event/)
	ensure
		body&.close
	end
end

describe Protocol::HTTP::Executor::Body::StreamOutput do
	it "tracks its writable lifecycle" do
		channel = ExecutorBodyOutputFixtures::Channel.new
		output = subject.new(channel)
		
		expect(output).not.to be(:closed?)
		expect(output).to be(:empty?)
		expect(output.write("hello")).to be == 5
		expect(output.flush).to be_nil
		expect(channel.writes).to be == [[:chunk, "hello"]]
		
		output.close
		expect(output).to be(:closed?)
		expect do
			output.write("world")
		end.to raise_exception(IOError, message: be =~ /closed/)
	end
end
