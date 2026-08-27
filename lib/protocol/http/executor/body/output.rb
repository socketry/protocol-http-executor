# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/body/readable"

module Protocol
	module HTTP
		module Executor
			module Body
				# A response body read from the worker output channel.
				class Output < ::Protocol::HTTP::Body::Readable
					# Initialize a remote response body.
					#
					# @parameter execution [Execution] The owning execution.
					# @parameter headers [Protocol::HTTP::Headers] The response headers to receive trailers.
					# @parameter metadata [Hash] The remote response body metadata.
					def initialize(execution, headers, metadata)
						@execution = execution
						@headers = headers
						@length = metadata[:length]
						@stream = metadata[:stream]
						@mode = nil
						@finished = false
					end
					
					# @attribute [Integer | Nil] The remote response body length.
					attr :length
					
					# @returns [Boolean] Whether the remote body prefers direct streaming.
					def stream?
						@stream
					end
					
					# @returns [Boolean] Whether the remote body has finished.
					def empty?
						@finished
					end
					
					# Read the next response body chunk.
					def read
						return nil if @finished
						
						start(:read)
						return read_output
					end
					
					# Stream the remote body directly through the given duplex stream.
					def call(stream)
						unless stream?
							return super(stream)
						end
						
						start(:stream)
						input_task = @execution.stream_input(stream)
						error = nil
						
						begin
							while chunk = read_output
								stream.write(chunk)
								stream.flush
							end
						rescue => error
							@execution.cancel(error)
							raise
						ensure
							input_task&.cancel
							stream.close(error)
							@execution.finish unless error
						end
					end
					
					# Close the response body and cancel unfinished execution.
					def close(error = nil)
						unless @finished
							@finished = true
							@execution.cancel(error)
						end
					end
					
					private
					
					def start(mode)
						if @mode && @mode != mode
							raise IOError, "The response body is already being consumed using #{@mode.inspect}!"
						end
						
						unless @mode
							@mode = mode
							@execution.control.write(:consume, mode)
							@execution.close_input if mode == :read
						end
					end
					
					def read_output
						loop do
							message = @execution.body.read
							unless message
								@finished = true
								@execution.finish
								return nil
							end
							
							type, payload = message
							
							case type
							when :chunk
								return payload
							when :trailers
								apply_trailers(payload)
							when :error
								@finished = true
								@execution.finish
								raise RemoteError.new(payload)
							else
								raise ClosedError, "Unexpected output event: #{type.inspect}!"
							end
						end
					end
					
					def apply_trailers(fields)
						@headers.trailer!
						fields.each do |key, value|
							@headers.add(key, value, trailer: true)
						end
					end
				end
				
				# A writable output used while executing a streamable body in the worker.
				class StreamOutput
					# Initialize a stream output.
					#
					# @parameter channel [Channel] The worker output channel.
					def initialize(channel)
						@channel = channel
						@closed = false
					end
					
					# Write an output chunk.
					def write(chunk)
						raise IOError, "The stream output is closed!" if @closed
						
						@channel.write(:chunk, chunk)
						return chunk.bytesize
					end
					
					alias << write
					
					# Flush pending output.
					def flush
					end
					
					# Close the stream output for writing.
					def close_write(error = nil)
						@closed = true
					end
					
					# Close the stream output for writing.
					def close(error = nil)
						close_write(error)
					end
					
					# @returns [Boolean] Whether the output has been closed.
					def closed?
						@closed
					end
					
					# @returns [Boolean] Whether the output contains pending chunks.
					def empty?
						true
					end
				end
			end
		end
	end
end
