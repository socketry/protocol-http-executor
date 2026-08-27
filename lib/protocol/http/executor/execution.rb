# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "async/task"
require "protocol/http/response"

module Protocol
	module HTTP
		module Executor
			# Manages one request and its isolated worker transport.
			class Execution
				# Initialize an execution.
				#
				# @parameter endpoint [Transport::Endpoint] The caller endpoint.
				# @parameter backend [Thread | Ractor] The isolated execution context.
				# @parameter request [Protocol::HTTP::Request] The original request.
				# @parameter parent [Async::Task] The parent task for body forwarding.
				def initialize(endpoint, backend, request, parent)
					@endpoint = endpoint
					@backend = backend
					@request = request
					@parent = parent
					@input_task = nil
					@input_close_task = nil
					@finished = false
					@mutex = Mutex.new
				end
				
				# @attribute [Channel] The control channel.
				def control
					@endpoint.control
				end
				
				# @attribute [Channel] The bidirectional body channel.
				def body
					@endpoint.body
				end
				
				# Start the worker request and wait for the response head.
				#
				# @returns [Protocol::HTTP::Response] The reconstructed response.
				def call
					description = request_description(@request)
					control.write(:request, description)
					
					if description[:body]
						@input_task = @parent.async do
							forward_request_body(@request.body)
						end
					end
					
					wait_for_response
				rescue
					cancel($!)
					raise
				end
				
				# Forward upgraded-stream input after the request body phase.
				#
				# @parameter stream [IO | Object] The caller's duplex stream.
				# @returns [Async::Task] The forwarding task.
				def stream_input(stream)
					@parent.async do
						@input_task&.wait
						
						while chunk = read_stream_chunk(stream)
							body.write(:stream_chunk, chunk)
						end
					rescue => error
						begin
							body.write(:stream_error, RemoteError.dump(error))
						rescue ClosedError
							# The worker has already finished:
						end
					ensure
						body.close_write
					end
				end
				
				# Finish the request direction once the initial request body has been forwarded.
				def close_input
					@input_close_task ||= @parent.async do
						@input_task&.wait
						body.close_write
					end
				end
				
				# Finish the execution and release its transport.
				def finish
					return unless transition_to_finished
					
					@input_task&.cancel
					@input_close_task&.cancel
					@endpoint.close
					@backend.join
					return nil
				end
				
				# Cancel the execution and release its transport.
				#
				# @parameter error [Exception | Nil] The cancellation reason.
				def cancel(error = nil)
					return unless transition_to_finished
					
					begin
						control.write(:cancel, error && RemoteError.dump(error))
					rescue ClosedError
						# The worker has already finished:
					end
					
					@input_task&.cancel
					@input_close_task&.cancel
					@request.close(error)
					@endpoint.close
					return nil
				end
				
				private
				
				def wait_for_response
					loop do
						message = control.read
						raise ClosedError unless message
						
						type, payload = message
						case type
						when :interim_response
							status, fields = payload
							@request.send_interim_response(status, ::Protocol::HTTP::Headers[fields])
						when :response
							return build_response(payload)
						when :error
							raise RemoteError.new(payload)
						else
							raise ClosedError, "Unexpected control event: #{type.inspect}!"
						end
					end
				end
				
				def build_response(description)
					headers = ::Protocol::HTTP::Headers[description[:headers]]
					apply_trailers(headers, description[:trailers])
					
					body = if metadata = description[:body]
						Body::Output.new(self, headers, metadata)
					end
					
					response = ::Protocol::HTTP::Response.new(
						description[:version],
						description[:status],
						headers,
						body,
						description[:protocol],
					)
					
					finish unless body
					return response
				end
				
				def request_description(request)
					body = request.body
					body_metadata = Worker.body_metadata(body)
					trailers = nil
					
					unless body_metadata
						trailers = request.headers.trailer.to_a
						trailers = nil if trailers.empty?
					end
					
					return {
						scheme: request.scheme,
						authority: request.authority,
						method: request.method,
						path: request.path,
						version: request.version,
						headers: request.headers.header.to_a,
						trailers: trailers,
						body: body_metadata,
						protocol: request.protocol,
						peer: request.peer&.address,
					}
				end
				
				def forward_request_body(body)
					while chunk = body.read
						self.body.write(:chunk, chunk)
					end
					
					trailers = @request.headers.trailer.to_a
					self.body.write(:trailers, trailers) unless trailers.empty?
					self.body.write(:end)
				rescue => error
					begin
						self.body.write(:error, RemoteError.dump(error))
					rescue ClosedError
						# The worker has stopped reading the request body:
					end
				ensure
					body.close(error)
				end
				
				def read_stream_chunk(stream)
					if stream.respond_to?(:read_partial)
						return stream.read_partial
					end
					
					return stream.readpartial(64 * 1024)
				rescue EOFError
					return nil
				end
				
				def apply_trailers(headers, trailers)
					return unless trailers
					
					headers.trailer!
					trailers.each{|key, value| headers.add(key, value, trailer: true)}
				end
				
				def transition_to_finished
					@mutex.synchronize do
						return false if @finished
						
						@finished = true
						return true
					end
				end
			end
		end
	end
end
