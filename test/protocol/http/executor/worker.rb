# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"

module ExecutorWorkerFixtures
	class CloseFailureResponse < Protocol::HTTP::Response
		def close(error = nil)
			raise "response close failed"
		end
	end
	
	REQUEST = {
		scheme: "https",
		authority: "example.com",
		method: "GET",
		path: "/",
		version: "HTTP/1.1",
		headers: [],
		trailers: nil,
		body: nil,
		protocol: nil,
		peer: nil,
	}.freeze
end

describe Protocol::HTTP::Executor::Worker do
	it "reports failures after the response head on the body channel" do
		client, worker_streams = Protocol::HTTP::Executor::Transport.pair
		worker = Protocol::HTTP::Executor::Transport::Endpoint.new(*worker_streams)
		application = proc{ExecutorWorkerFixtures::CloseFailureResponse.new(nil, 200)}
		
		client.control.write(:request, ExecutorWorkerFixtures::REQUEST)
		thread = Thread.new{subject.execute(application, worker)}
		
		type, response = client.control.read
		expect(type).to be == :response
		expect(response[:status]).to be == 200
		
		type, description = client.body.read
		expect(type).to be == :error
		expect(description[:message]).to be =~ /response close failed/
		
		thread.join
	ensure
		client&.close
		worker&.close
	end
	
	it "reports unknown response consumption modes" do
		client, worker_streams = Protocol::HTTP::Executor::Transport.pair
		worker = Protocol::HTTP::Executor::Transport::Endpoint.new(*worker_streams)
		response = Protocol::HTTP::Response[200, body: ["hello"]]
		
		client.control.write(:consume, :unknown)
		subject.consume(response, nil, worker)
		
		type, description = client.body.read
		expect(type).to be == :error
		expect(description[:message]).to be =~ /Unknown response consumption mode/
	ensure
		client&.close
		worker&.close
	end
end
