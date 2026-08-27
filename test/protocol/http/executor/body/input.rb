# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"

describe Protocol::HTTP::Executor::Body::Input do
	def channel_pair
		left, right = Socket.pair(:UNIX, :STREAM, 0)
		return Protocol::HTTP::Executor::Channel.new(left), Protocol::HTTP::Executor::Channel.new(right)
	end
	
	it "preserves metadata, chunks, trailers, and completion" do
		reader, writer = channel_pair
		headers = Protocol::HTTP::Headers.new
		body = subject.new(reader, headers, length: 5, stream: true)
		
		writer.write(:chunk, "hello")
		writer.write(:trailers, [["etag", "request-tag"]])
		writer.write(:end)
		
		expect(body.length).to be == 5
		expect(body).to be(:stream?)
		expect(body).not.to be(:empty?)
		expect(body.read).to be == "hello"
		expect(body.read).to be_nil
		expect(body).to be(:empty?)
		expect(headers.trailer.to_a).to be == [["etag", "request-tag"]]
	ensure
		reader&.close
		writer&.close
	end
	
	it "reports remote body errors" do
		reader, writer = channel_pair
		body = subject.new(reader, Protocol::HTTP::Headers.new, length: nil, stream: false)
		writer.write(:error, Protocol::HTTP::Executor::RemoteError.dump(RuntimeError.new("input failed")))
		
		expect do
			body.read
		end.to raise_exception(Protocol::HTTP::Executor::RemoteError, message: be =~ /input failed/)
		expect(body).to be(:empty?)
	ensure
		reader&.close
		writer&.close
	end
	
	it "rejects unexpected body events" do
		reader, writer = channel_pair
		body = subject.new(reader, Protocol::HTTP::Headers.new, length: nil, stream: false)
		writer.write(:unexpected)
		
		expect do
			body.read
		end.to raise_exception(Protocol::HTTP::Executor::ClosedError, message: be =~ /Unexpected input event/)
	ensure
		reader&.close
		writer&.close
	end
	
	it "can stop reading before completion" do
		reader, writer = channel_pair
		body = subject.new(reader, Protocol::HTTP::Headers.new, length: nil, stream: false)
		
		body.close
		
		expect(body.read).to be_nil
	ensure
		reader&.close
		writer&.close
	end
end

describe Protocol::HTTP::Executor::Body::StreamInput do
	def channel_pair
		left, right = Socket.pair(:UNIX, :STREAM, 0)
		return Protocol::HTTP::Executor::Channel.new(left), Protocol::HTTP::Executor::Channel.new(right)
	end
	
	it "continues after the request boundary and applies trailers" do
		reader, writer = channel_pair
		headers = Protocol::HTTP::Headers.new
		body = subject.new(reader, headers)
		
		writer.write(:chunk, "request")
		writer.write(:trailers, [["etag", "request-tag"]])
		writer.write(:end)
		writer.write(:stream_chunk, "stream")
		writer.close_write
		
		expect(body.read).to be == "request"
		expect(body.read).to be == "stream"
		expect(body.read).to be_nil
		expect(headers.trailer.to_a).to be == [["etag", "request-tag"]]
	ensure
		reader&.close
		writer&.close
	end
	
	it "reports remote stream errors" do
		reader, writer = channel_pair
		body = subject.new(reader, Protocol::HTTP::Headers.new)
		writer.write(:stream_error, Protocol::HTTP::Executor::RemoteError.dump(RuntimeError.new("stream failed")))
		
		expect do
			body.read
		end.to raise_exception(Protocol::HTTP::Executor::RemoteError, message: be =~ /stream failed/)
		expect(body.read).to be_nil
	ensure
		reader&.close
		writer&.close
	end
	
	it "rejects unexpected stream events" do
		reader, writer = channel_pair
		body = subject.new(reader, Protocol::HTTP::Headers.new)
		writer.write(:unexpected)
		
		expect do
			body.read
		end.to raise_exception(Protocol::HTTP::Executor::ClosedError, message: be =~ /Unexpected stream input event/)
	ensure
		reader&.close
		writer&.close
	end
	
	it "can stop reading" do
		reader, writer = channel_pair
		body = subject.new(reader, Protocol::HTTP::Headers.new)
		
		body.close
		
		expect(body.read).to be_nil
	ensure
		reader&.close
		writer&.close
	end
end
