# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/response"

# A deterministic Protocol::HTTP application with controllable CPU and I/O work.
module Busy
	DEFAULT_CPU = Integer(ENV.fetch("BUSY_CPU", "2000000"))
	DEFAULT_IO = Float(ENV.fetch("BUSY_IO", "0"))
	
	raise ArgumentError, "BUSY_CPU must not be negative!" if DEFAULT_CPU.negative?
	raise ArgumentError, "BUSY_IO must not be negative!" if DEFAULT_IO.negative?
	
	module_function
	
	def close
	end
	
	def call(request)
		path, _, query = request.path.partition("?")
		return Protocol::HTTP::Response[404] unless path == "/busy"
		
		cpu, io = parameters(query)
		result = calculate(cpu)
		sleep(io / 1000.0) if io.positive?
		body = "cpu=#{cpu} io=#{io} result=#{result}\n"
		
		return Protocol::HTTP::Response[
			200,
			{"content-type" => "text/plain"},
			[body],
		]
	end
	
	def parameters(query)
		cpu = DEFAULT_CPU
		io = DEFAULT_IO
		
		query.split("&").each do |field|
			name, value = field.split("=", 2)
			
			case name
			when "cpu"
				cpu = Integer(value)
			when "io"
				io = Float(value)
			end
		end
		
		raise ArgumentError, "cpu must not be negative!" if cpu.negative?
		raise ArgumentError, "io must not be negative!" if io.negative?
		
		return cpu, io
	end
	
	def calculate(iterations)
		value = 0
		
		iterations.times do |index|
			value = ((value * 1_664_525) + index + 1_013_904_223) & 0xffff_ffff
		end
		
		return value
	end
end
