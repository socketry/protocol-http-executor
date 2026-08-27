# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/body/readable"

module Protocol
	module HTTP
		module Executor
			# @namespace
			module Body
				# A request body reconstructed from input channel events.
				class Input < ::Protocol::HTTP::Body::Readable
					# Initialize an input body.
					#
					# @parameter channel [Channel] The input channel.
					# @parameter headers [Protocol::HTTP::Headers] The request headers to receive trailers.
					# @parameter metadata [Hash] The original body metadata.
					def initialize(channel, headers, metadata)
						@channel = channel
						@headers = headers
						@length = metadata[:length]
						@stream = metadata[:stream]
						@finished = false
						@closed = false
					end
					
					# @attribute [Integer | Nil] The original body length.
					attr :length
					
					# @returns [Boolean] Whether the original body preferred streaming.
					def stream?
						@stream
					end
					
					# @returns [Boolean] Whether the body has finished.
					def empty?
						@finished
					end
					
					# Read the next request body chunk.
					#
					# @returns [String | Nil] The next chunk, or `nil` after body completion.
					def read
						return nil if @closed || @finished
						
						loop do
							message = @channel.read
							raise ClosedError unless message
							
							type, payload = message
							
							case type
							when :chunk
								return payload
							when :trailers
								apply_trailers(payload)
							when :end
								@finished = true
								return nil
							when :error
								@finished = true
								raise RemoteError.new(payload)
							else
								raise ClosedError, "Unexpected input event: #{type.inspect}!"
							end
						end
					end
					
					# Close the request body.
					#
					# A body closed after EOF leaves the channel available for a subsequent upgraded stream.
					def close(error = nil)
						return if @closed
						
						@closed = true
						@channel.close unless @finished
					end
					
					private
					
					def apply_trailers(fields)
						@headers.trailer!
						fields.each do |key, value|
							@headers.add(key, value, trailer: true)
						end
					end
				end
				
				# An upgraded stream input that follows the initial request body phase.
				class StreamInput < ::Protocol::HTTP::Body::Readable
					# Initialize a stream input.
					#
					# @parameter channel [Channel] The input channel.
					# @parameter headers [Protocol::HTTP::Headers] The request headers to receive trailers.
					def initialize(channel, headers)
						@channel = channel
						@headers = headers
						@closed = false
					end
					
					# Read the next request or upgraded-stream chunk.
					def read
						return nil if @closed
						
						loop do
							message = @channel.read
							raise ClosedError unless message
							
							type, payload = message
							
							case type
							when :chunk, :stream_chunk
								return payload
							when :trailers
								@headers.trailer!
								payload.each{|key, value| @headers.add(key, value, trailer: true)}
							when :end
								# The request body ended; an upgraded stream may follow:
								next
							when :stream_end
								@closed = true
								return nil
							when :error, :stream_error
								@closed = true
								raise RemoteError.new(payload)
							else
								raise ClosedError, "Unexpected stream input event: #{type.inspect}!"
							end
						end
					end
					
					# Close the stream input channel.
					def close(error = nil)
						return if @closed
						
						@closed = true
						@channel.close
					end
				end
			end
		end
	end
end
