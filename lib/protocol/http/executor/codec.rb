# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "msgpack"
require "socket"

module Protocol
	module HTTP
		module Executor
			# Serialization codecs for execution channel messages.
			module Codec
				# MessagePack serialization for thread execution.
				class MessagePack
					SYMBOL_TYPE = 0
					ADDRESS_TYPE = 1
					
					# Initialize a MessagePack factory with the protocol's extension types.
					def initialize
						@factory = ::MessagePack::Factory.new
						@factory.register_type(SYMBOL_TYPE, Symbol, packer: ->(symbol){symbol.to_s}, unpacker: ->(string){string.to_sym})
						@factory.register_type(
							ADDRESS_TYPE,
							Addrinfo,
							packer: ->(address){::MessagePack.pack([address.to_sockaddr, address.pfamily, address.socktype, address.protocol])},
							unpacker: ->(data){Addrinfo.new(*::MessagePack.unpack(data))},
						)
					end
					
					# Serialize a protocol message.
					#
					# @parameter message [Object] The message to serialize.
					# @returns [String] The serialized message.
					def dump(message)
						@factory.dump(message)
					end
					
					# Deserialize a protocol message.
					#
					# @parameter data [String] The serialized message.
					# @returns [Object] The deserialized message.
					def load(data)
						@factory.load(data)
					end
				end
				
				# Marshal serialization for Ractor execution, where MessagePack's native extension is not available.
				class Marshal
					# Serialize a protocol message.
					#
					# @parameter message [Object] The message to serialize.
					# @returns [String] The serialized message.
					def dump(message)
						::Marshal.dump(message)
					end
					
					# Deserialize a protocol message.
					#
					# @parameter data [String] The serialized message.
					# @returns [Object] The deserialized message.
					def load(data)
						::Marshal.load(data)
					end
				end
			end
		end
	end
end
