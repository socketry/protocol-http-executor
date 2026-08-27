# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "socket"

module Protocol
	module HTTP
		module Executor
			# A per-request transport with independent control, input, and output channels.
			module Transport
				# One endpoint of an execution transport.
				class Endpoint
					# Initialize an endpoint from its connected IO objects.
					#
					# @parameter control [IO] The bidirectional control stream.
					# @parameter input [IO] The request/input body stream.
					# @parameter output [IO] The response/output body stream.
					def initialize(control, input, output)
						@control = Channel.new(control)
						@input = Channel.new(input)
						@output = Channel.new(output)
					end
					
					# @attribute [Channel] The bidirectional control channel.
					attr :control
					
					# @attribute [Channel] The request/input body channel.
					attr :input
					
					# @attribute [Channel] The response/output body channel.
					attr :output
					
					# Close all channels.
					def close
						@control.close
						@input.close
						@output.close
					end
				end
				
				# Create connected client and worker transport endpoints.
				#
				# @returns [Array(Endpoint, Array(IO))] The client endpoint and worker IO objects.
				def self.pair
					client_control, worker_control = Socket.pair(:UNIX, :STREAM, 0)
					client_input, worker_input = Socket.pair(:UNIX, :STREAM, 0)
					worker_output, client_output = Socket.pair(:UNIX, :STREAM, 0)
					
					client = Endpoint.new(client_control, client_input, client_output)
					worker = [worker_control, worker_input, worker_output]
					
					return client, worker
				end
			end
		end
	end
end
