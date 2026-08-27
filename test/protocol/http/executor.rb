# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"
require "protocol/http/body/buffered"
require "protocol/http/body/streamable"
require "protocol/http/body/writable"
require "sus/fixtures/async"

module ExecutorFixtures
	# A body which adds a trailer immediately before EOF.
	class TrailerBody < Protocol::HTTP::Body::Readable
		# Initialize the trailer body.
		#
		# @parameter headers [Protocol::HTTP::Headers] The response headers.
		def initialize(headers)
			@headers = headers
			@chunk = "response-body"
		end
		
		# Read the body and append its trailer before EOF.
		def read
			if chunk = @chunk
				@chunk = nil
				return chunk
			end
			
			unless @headers.trailer?
				@headers.trailer!
				@headers.add("etag", "response-tag", trailer: true)
			end
			
			return nil
		end
	end
	
	# A body which fails after producing one chunk.
	class ErrorBody < Protocol::HTTP::Body::Readable
		# Initialize the failing body.
		def initialize
			@chunk = "partial"
		end
		
		# Read one chunk and then fail.
		def read
			if chunk = @chunk
				@chunk = nil
				return chunk
			end
			
			raise "response body failed"
		end
	end
	
	# A request body which fails before producing a chunk.
	class FailingBody < Protocol::HTTP::Body::Readable
		# Fail while reading the body.
		def read
			raise "request body failed"
		end
	end
	
	# An IO-style duplex stream which uses `readpartial` rather than `read_partial`.
	class DuplexStream
		# Initialize the stream with input chunks.
		def initialize(chunks = [], error: nil)
			@chunks = chunks
			@error = error
			@output = +""
			@closed = false
		end
		
		# Read the next input chunk.
		def readpartial(size)
			raise @error if @error
			raise EOFError if @chunks.empty?
			
			return @chunks.shift
		end
		
		# Write an output chunk.
		def write(chunk)
			@output << chunk
			return chunk.bytesize
		end
		
		# Flush pending output.
		def flush
		end
		
		# Close the stream.
		def close(error = nil)
			@closed = true
		end
		
		# @attribute [String] The collected output.
		attr :output
		
		# @returns [Boolean] Whether the stream was closed.
		def closed?
			@closed
		end
	end
	
	# A duplex stream exposing the Protocol::HTTP `read_partial` interface.
	class PartialStream < DuplexStream
		# Read the next input chunk.
		def read_partial
			readpartial(64 * 1024)
		end
	end
	
	# A request with an explicit peer address.
	class PeerRequest < Protocol::HTTP::Request
		# Initialize the request with a peer.
		#
		# @parameter peer [Protocol::HTTP::Peer] The remote peer.
		def initialize(*arguments, peer:)
			@peer = peer
			super(*arguments)
		end
		
		# @attribute [Protocol::HTTP::Peer] The remote peer.
		attr :peer
	end
	
	# A stateless application which is shareable with a Ractor.
	module Application
		# Execute one fixture route.
		#
		# @parameter request [Protocol::HTTP::Request] The request.
		# @returns [Protocol::HTTP::Response] The response.
		def self.call(request)
			case request.path
			when "/metadata"
				metadata(request)
			when "/echo"
				echo(request)
			when "/empty"
				Protocol::HTTP::Response[200, body: [request.body ? "body" : "nil"]]
			when "/interim"
				request.send_interim_response(103, {"link" => "</style.css>; rel=preload"})
				Protocol::HTTP::Response[200]
			when "/response-trailers"
				headers = Protocol::HTTP::Headers["trailer" => "etag"]
				Protocol::HTTP::Response[200, headers: headers, body: TrailerBody.new(headers)]
			when "/empty-response-trailers"
				headers = Protocol::HTTP::Headers["trailer" => "etag"]
				headers.trailer!
				headers.add("etag", "empty-response-tag", trailer: true)
				Protocol::HTTP::Response[204, headers: headers]
			when "/request-trailers"
				Protocol::HTTP::Response[200, body: [request.headers["etag"].to_s]]
			when "/error-before"
				raise "application failed"
			when "/error-after"
				Protocol::HTTP::Response[200, body: ErrorBody.new]
			when "/stream"
				stream(request)
			when "/cancel"
				Protocol::HTTP::Response[200, body: ["pending"]]
			else
				Protocol::HTTP::Response[404]
			end
		end
		
		# Close the fixture application.
		def self.close
		end
		
		# Return reconstructed request metadata.
		def self.metadata(request)
			body = [
				request.scheme,
				request.authority,
				request.method,
				request.path,
				request.version,
				request.headers["x-test"],
				request.protocol,
				request.peer&.ip_address,
			].join("|")
			
			return Protocol::HTTP::Response.new(
				"HTTP/2",
				201,
				Protocol::HTTP::Headers["content-type" => "text/plain"],
				Protocol::HTTP::Body::Buffered.wrap(body),
				"fixture",
			)
		end
		
		# Echo the request body and expose its trailer.
		def self.echo(request)
			body = request.read
			headers = Protocol::HTTP::Headers["x-request-etag" => request.headers["etag"]]
			return Protocol::HTTP::Response[200, headers: headers, body: [body]]
		end
		
		# Echo both the initial request body and subsequent duplex input.
		def self.stream(request)
			body = Protocol::HTTP::Body::Streamable.response(request) do |stream|
				while chunk = stream.read_partial
					stream.write(chunk)
					stream.flush
				end
			rescue => error
			ensure
				stream.close(error)
			end
			
			return Protocol::HTTP::Response[101, body: body, protocol: request.protocol]
		end
	end
end

describe Protocol::HTTP::Executor::Transport do
	it "uses one independently half-closable body socket" do
		client, worker_streams = subject.pair
		worker = subject::Endpoint.new(*worker_streams)
		
		expect(worker_streams.size).to be == 2
		
		client.body.write(:request, "hello")
		expect(worker.body.read).to be == [:request, "hello"]
		
		client.body.close_write
		expect(worker.body.read).to be_nil
		
		worker.body.write(:response, "world")
		expect(client.body.read).to be == [:response, "world"]
		
		worker.body.close_write
		expect(client.body.read).to be_nil
	ensure
		client&.close
		worker&.close
	end
end

ExecutorBehavior = Sus::Shared("HTTP executor") do |executor_class|
	include Sus::Fixtures::Async::ReactorContext
	
	let(:executor) {executor_class.new(ExecutorFixtures::Application)}
	
	after do
		executor.close
	end
	
	it "preserves request and response metadata" do
		peer = Protocol::HTTP::Peer.new(Addrinfo.tcp("127.0.0.1", 9292))
		request = ExecutorFixtures::PeerRequest.new(
			"https",
			"example.com",
			"POST",
			"/metadata",
			"HTTP/1.1",
			Protocol::HTTP::Headers["x-test" => "value"],
			nil,
			"example",
			peer: peer,
		)
		
		response = executor.call(request)
		
		expect(response).to have_attributes(
			version: be == "HTTP/2",
			status: be == 201,
			protocol: be == "fixture",
		)
		expect(response.read).to be == "https|example.com|POST|/metadata|HTTP/1.1|value|example|127.0.0.1"
	end
	
	it "omits an empty request body" do
		request = Protocol::HTTP::Request["POST", "/empty", body: []]
		expect(executor.call(request).read).to be == "nil"
	end
	
	it "streams request chunks and trailers" do
		headers = Protocol::HTTP::Headers["trailer" => "etag"]
		headers.trailer!
		headers.add("etag", "request-tag", trailer: true)
		request = Protocol::HTTP::Request["POST", "/echo", headers: headers, body: ["hello", " world"]]
		
		response = executor.call(request)
		
		expect(response.headers["x-request-etag"]).to be == ["request-tag"]
		expect(response.read).to be == "hello world"
	end
	
	it "preserves trailers on a request without a body" do
		headers = Protocol::HTTP::Headers["trailer" => "etag"]
		headers.trailer!
		headers.add("etag", "request-tag", trailer: true)
		
		response = executor.call(Protocol::HTTP::Request["GET", "/request-trailers", headers: headers])
		
		expect(response.read).to be == "request-tag"
	end
	
	it "forwards interim responses" do
		interim = []
		request = Protocol::HTTP::Request["GET", "/interim", interim_response: proc{|status, headers| interim << [status, headers["link"]]}]
		
		expect(executor.call(request).status).to be == 200
		expect(interim).to be == [[103, ["</style.css>; rel=preload"]]]
	end
	
	it "applies response trailers before EOF" do
		response = executor.call(Protocol::HTTP::Request["GET", "/response-trailers"])
		
		expect(response.read).to be == "response-body"
		expect(response.headers.trailer.to_a).to be == [["etag", "response-tag"]]
	end
	
	it "preserves trailers on a response without a body" do
		response = executor.call(Protocol::HTTP::Request["GET", "/empty-response-trailers"])
		
		expect(response.status).to be == 204
		expect(response.headers.trailer.to_a).to be == [["etag", "empty-response-tag"]]
	end
	
	it "reports application errors before the response" do
		expect do
			executor.call(Protocol::HTTP::Request["GET", "/error-before"])
		end.to raise_exception(Protocol::HTTP::Executor::RemoteError, message: be =~ /application failed/)
	end
	
	it "reports body errors after the response" do
		response = executor.call(Protocol::HTTP::Request["GET", "/error-after"])
		
		expect(response.body.read).to be == "partial"
		expect do
			response.body.read
		end.to raise_exception(Protocol::HTTP::Executor::RemoteError, message: be =~ /response body failed/)
	end
	
	it "reports request body errors" do
		request = Protocol::HTTP::Request["POST", "/echo", body: ExecutorFixtures::FailingBody.new]
		
		expect do
			executor.call(request)
		end.to raise_exception(Protocol::HTTP::Executor::RemoteError, message: be =~ /request body failed/)
	end
	
	it "supports direct bidirectional streaming" do
		request = Protocol::HTTP::Request["GET", "/stream", body: ["request-"], protocol: "example"]
		response = executor.call(request)
		stream = ExecutorFixtures::DuplexStream.new(["stream"])
		
		expect(response.body).to be(:stream?)
		response.body.call(stream)
		
		expect(response.protocol).to be == "example"
		expect(stream.output).to be == "request-stream"
		expect(stream).to be(:closed?)
	end
	
	it "forwards upgraded-stream input errors" do
		response = executor.call(Protocol::HTTP::Request["GET", "/stream"])
		stream = ExecutorFixtures::DuplexStream.new(error: RuntimeError.new("stream input failed"))
		
		response.body.call(stream)
		
		expect(stream).to be(:closed?)
	end
	
	it "supports protocol-style upgraded streams" do
		response = executor.call(Protocol::HTTP::Request["GET", "/stream"])
		stream = ExecutorFixtures::PartialStream.new(["protocol-stream"])
		
		response.body.call(stream)
		
		expect(stream.output).to be == "protocol-stream"
	end
	
	it "closes an unfinished request body when the response is abandoned" do
		body = Protocol::HTTP::Body::Writable.new
		request = Protocol::HTTP::Request["POST", "/cancel", body: body]
		response = executor.call(request)
		
		response.close
		
		expect(body).to be(:closed?)
	end
end

describe Protocol::HTTP::Executor::Threaded do
	it_behaves_like ExecutorBehavior, Protocol::HTTP::Executor::Threaded
end

if Protocol::HTTP::Executor::Ractored.supported?
	describe Protocol::HTTP::Executor::Ractored do
		it_behaves_like ExecutorBehavior, Protocol::HTTP::Executor::Ractored
		
		it "rejects an unshareable application" do
			expect do
				subject.new(Object.new)
			end.to raise_exception(ArgumentError, message: be =~ /shareable/)
		end
	end
end
