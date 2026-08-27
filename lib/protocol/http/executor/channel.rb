# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

module Protocol
	module HTTP
		module Executor
			# A framed, bidirectional message channel over an `IO` object.
			class Channel
				HEADER_FORMAT = "N"
				HEADER_SIZE = 4
				MAXIMUM_FRAME_SIZE = 256 * 1024 * 1024
				
				# Initialize a channel over the given IO object.
				#
				# @parameter io [IO] The connected stream.
				def initialize(io)
					@io = io
					@write_mutex = Mutex.new
					@closed = false
				end
				
				# Send a typed message.
				#
				# @parameter type [Symbol] The message type.
				# @parameter payload [Object] The message payload.
				def write(type, payload = nil)
					data = Marshal.dump([type, payload])
					
					if data.bytesize > MAXIMUM_FRAME_SIZE
						raise ArgumentError, "Frame is too large: #{data.bytesize} bytes!"
					end
					
					frame = [data.bytesize].pack(HEADER_FORMAT) << data
					
					@write_mutex.synchronize do
						raise ClosedError if @closed
						
						write_all(frame)
					end
					
					return nil
				rescue IOError, SystemCallError => error
					raise ClosedError, error.message
				end
				
				# Read the next typed message.
				#
				# @returns [Array(Symbol, Object) | Nil] The next message, or `nil` after a clean close.
				def read
					header = read_exactly(HEADER_SIZE, eof: true)
					return nil unless header
					
					length = header.unpack1(HEADER_FORMAT)
					if length > MAXIMUM_FRAME_SIZE
						raise ClosedError, "Invalid frame size: #{length} bytes!"
					end
					
					return Marshal.load(read_exactly(length))
				rescue EOFError, IOError, SystemCallError => error
					raise ClosedError, error.message
				end
				
				# Close the underlying IO object.
				def close
					return if @closed
					
					@closed = true
					@io.close
				rescue IOError
					# The channel was already closed concurrently:
				end
				
				# @returns [Boolean] Whether the channel has been closed.
				def closed?
					@closed || @io.closed?
				end
				
				private
				
				# Write the complete buffer to the IO object.
				def write_all(buffer)
					offset = 0
					
					while offset < buffer.bytesize
						offset += @io.write(buffer.byteslice(offset, buffer.bytesize - offset))
					end
				end
				
				# Read exactly the requested number of bytes.
				def read_exactly(length, eof: false)
					buffer = String.new(capacity: length, encoding: Encoding::BINARY)
					
					while buffer.bytesize < length
						begin
							buffer << @io.readpartial(length - buffer.bytesize)
						rescue EOFError
							if eof && buffer.empty?
								return nil
							end
							
							raise
						end
					end
					
					return buffer
				end
			end
		end
	end
end
