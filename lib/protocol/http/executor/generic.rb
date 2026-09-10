# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "async/task"
require "protocol/http/middleware"

module Protocol
	module HTTP
		module Executor
			# The common middleware implementation for isolated execution contexts.
			class Generic < ::Protocol::HTTP::Middleware
				CODEC = Codec::MessagePack
				
				# Execute a request using a new isolated execution context.
				#
				# @parameter request [Protocol::HTTP::Request] The request to execute.
				# @returns [Protocol::HTTP::Response] The remote response.
				def call(request)
					parent = ::Async::Task.current
					codec = self.class::CODEC
					endpoint, worker_streams = Transport.pair(codec)
					backend = spawn(worker_streams, codec)
					
					Execution.new(endpoint, backend, request, parent).call
				rescue
					endpoint&.close
					raise
				end
				
				private
				
				# Spawn the isolated execution context.
				#
				# @parameter worker_streams [Array(IO)] The worker transport streams.
				# @parameter codec [Class] The message serialization codec.
				# @returns [Thread | Ractor] The isolated execution context.
				def spawn(worker_streams, codec)
					raise NotImplementedError
				end
			end
		end
	end
end
