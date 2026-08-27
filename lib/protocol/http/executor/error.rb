# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/error"

module Protocol
	module HTTP
		module Executor
			# Raised when the remote execution context reports an error.
			class RemoteError < ::Protocol::HTTP::RemoteError
				# Convert an exception into a transport-safe description.
				#
				# @parameter error [Exception] The exception to describe.
				# @returns [Hash] A transport-safe error description.
				def self.dump(error)
					{
						class: error.class.name,
						message: error.message,
						backtrace: error.backtrace,
					}
				end
				
				# Initialize a remote error from its description.
				#
				# @parameter description [Hash] The remote error description.
				def initialize(description)
					@description = description
					
					super("#{description[:class]}: #{description[:message]}")
					self.set_backtrace(description[:backtrace]) if description[:backtrace]
				end
				
				# @attribute [Hash] The remote error description.
				attr :description
			end
			
			# Raised when an execution transport closes unexpectedly.
			class ClosedError < RemoteError
				# Initialize an unexpected transport closure.
				def initialize(message = "The execution transport closed unexpectedly.")
					super(class: self.class.name, message: message, backtrace: nil)
				end
			end
		end
	end
end
