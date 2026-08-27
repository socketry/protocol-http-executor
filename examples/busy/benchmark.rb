#!/usr/bin/env ruby
# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "async"
require "async/http/client"
require "async/http/endpoint"
require "etc"
require "rbconfig"
require "socket"
require "tempfile"
require "timeout"
require "uri"

REQUESTS = Integer(ENV.fetch("BUSY_REQUESTS", "120"))
CONCURRENCY = Integer(ENV.fetch("BUSY_CONCURRENCY", "12"))
CPU = Integer(ENV.fetch("BUSY_CPU", "2000000"))
IO_DELAY = Float(ENV.fetch("BUSY_IO", "50"))
PROCESSES = Integer(ENV.fetch("BUSY_PROCESSES", Etc.nprocessors.to_s))

CONFIGURATIONS = [
	["Inline", 1],
	["Threaded", 1],
	["Ractored", 1],
	["Inline", PROCESSES],
].uniq.freeze

WORKLOADS = [
	["CPU", "/busy?cpu=#{CPU}&io=0"],
	["I/O", "/busy?cpu=0&io=#{IO_DELAY}"],
	["Mixed", "/busy?cpu=#{CPU}&io=#{IO_DELAY}"],
].freeze

def available_endpoint
	server = TCPServer.new("127.0.0.1", 0)
	port = server.local_address.ip_port
	server.close
	
	return "http://127.0.0.1:#{port}"
end

def wait_until_ready(endpoint, pid, log)
	uri = URI(endpoint)
	deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
	
	loop do
		if Process.waitpid(pid, Process::WNOHANG)
			log.rewind
			raise "Server exited during startup:\n#{log.read}"
		end
		
		begin
			TCPSocket.open(uri.host, uri.port, &:close)
			return
		rescue Errno::ECONNREFUSED
			if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
				raise "Timed out waiting for #{endpoint}!"
			end
			
			sleep(0.01)
		end
	end
end

def stop_server(pid)
	Process.kill(:INT, -pid)
	Timeout.timeout(5){Process.wait(pid)}
rescue Errno::ECHILD, Errno::ESRCH
	# The server has already exited:
rescue Timeout::Error
	begin
		Process.kill(:TERM, -pid)
	rescue Errno::ESRCH
		# The server exited after the timeout:
	end
	
	begin
		Process.wait(pid)
	rescue Errno::ECHILD
		# The server was already reaped:
	end
end

def request(client, path)
	response = client.get(path)
	
	begin
		raise "Unexpected response status: #{response.status}!" unless response.status == 200
		
		return response.read
	ensure
		response.close
	end
end

def run_batch(endpoint, path, count, concurrency, expected = nil)
	latencies = []
	result = expected
	started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
	
	Sync do |parent|
		tasks = concurrency.times.map do |worker|
			parent.async do
				client = Async::HTTP::Client.new(endpoint)
				
				worker.step(count - 1, concurrency) do
					request_started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
					body = request(client, path)
					latencies << Process.clock_gettime(Process::CLOCK_MONOTONIC) - request_started_at
					
					result ||= body
					raise "Response body changed: #{body.inspect}!" unless body == result
				end
			ensure
				client&.close
			end
		end
		
		tasks.each(&:wait)
	end
	
	elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
	return elapsed, latencies, result
end

def percentile(values, percentage)
	values = values.sort
	index = ((values.length * percentage) / 100.0).ceil - 1
	return values.fetch(index)
end

def benchmark(backend, processes, endpoint_url, expectations)
	endpoint = Async::HTTP::Endpoint.parse(endpoint_url)
	falcon_path = Gem.bin_path("falcon", "falcon")
	
	Tempfile.create(["protocol-http-executor-busy-", ".log"]) do |log|
		pid = Process.spawn(
			{
				"BACKEND" => backend,
			},
			RbConfig.ruby,
			falcon_path,
			"serve",
			"--bind", endpoint_url,
			"--count", processes.to_s,
			"--no-restart",
			chdir: __dir__,
			out: log,
			err: log,
			pgroup: true,
		)
		
		begin
			wait_until_ready(endpoint_url, pid, log)
			
			return WORKLOADS.map do |name, path|
				_, _, expected = run_batch(endpoint, path, CONCURRENCY, CONCURRENCY, expectations[name])
				expectations[name] ||= expected
				elapsed, latencies = run_batch(endpoint, path, REQUESTS, CONCURRENCY, expected)
				
				{
					workload: name,
					backend: backend,
					processes: processes,
					requests_per_second: REQUESTS / elapsed,
					mean: latencies.sum / latencies.length,
					p95: percentile(latencies, 95),
				}
			end
		rescue
			log.flush
			log.rewind
			warn log.read
			raise
		ensure
			stop_server(pid)
		end
	end
end

raise ArgumentError, "BUSY_REQUESTS must be positive!" unless REQUESTS.positive?
raise ArgumentError, "BUSY_CONCURRENCY must be positive!" unless CONCURRENCY.positive?
raise ArgumentError, "BUSY_CPU must not be negative!" if CPU.negative?
raise ArgumentError, "BUSY_IO must not be negative!" if IO_DELAY.negative?
raise ArgumentError, "BUSY_PROCESSES must be positive!" unless PROCESSES.positive?

endpoint_url = ENV.fetch("BUSY_ENDPOINT", available_endpoint)
expectations = {}

puts "Ruby: #{RUBY_DESCRIPTION}"
puts "Platform: #{RUBY_PLATFORM}; processors: #{Etc.nprocessors}"
puts "Requests: #{REQUESTS}; concurrency: #{CONCURRENCY}; CPU iterations: #{CPU}; I/O delay: #{IO_DELAY} ms"
puts
puts "| Workload | Backend | Processes | Requests/second | Mean latency | p95 latency |"
puts "|---|---|---:|---:|---:|---:|"

CONFIGURATIONS.each do |backend, processes|
	benchmark(backend, processes, endpoint_url, expectations).each do |result|
		puts format(
			"| %<workload>s | %<backend>s | %<processes>d | %<requests_per_second>.2f | %<mean>.2f ms | %<p95>.2f ms |",
			workload: result[:workload],
			backend: result[:backend],
			processes: result[:processes],
			requests_per_second: result[:requests_per_second],
			mean: result[:mean] * 1000,
			p95: result[:p95] * 1000,
		)
	end
end
