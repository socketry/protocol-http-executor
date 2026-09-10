# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "socket"

module Protocol
	module HTTP
		module Executor
			# A per-request transport with independent control and full-duplex body channels.
			module Transport
				# One endpoint of an execution transport.
				class Endpoint
					# Initialize an endpoint from its connected IO objects.
					#
					# @parameter control [IO] The bidirectional control stream.
					# @parameter body [IO] The bidirectional request and response body stream.
					# @parameter codec [Class] The message serialization codec.
					def initialize(control, body, codec = Codec::MessagePack)
						@control = Channel.new(control, codec)
						@body = Channel.new(body, codec)
					end
					
					# @attribute [Channel] The bidirectional control channel.
					attr :control
					
					# @attribute [Channel] The bidirectional body channel.
					attr :body
					
					# Close all channels.
					def close
						@control.close
						@body.close
					end
				end
				
				# Create connected client and worker transport endpoints.
				#
				# @parameter codec [Class] The message serialization codec.
				# @returns [Array(Endpoint, Array(IO))] The client endpoint and worker IO objects.
				def self.pair(codec = Codec::MessagePack)
					client_control, worker_control = Socket.pair(:UNIX, :STREAM, 0)
					client_body, worker_body = Socket.pair(:UNIX, :STREAM, 0)
					
					client = Endpoint.new(client_control, client_body, codec)
					worker = [worker_control, worker_body]
					
					return client, worker
				end
			end
		end
	end
end
