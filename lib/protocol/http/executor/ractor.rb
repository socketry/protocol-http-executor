# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

module Protocol
	module HTTP
		module Executor
			# Executes each request in a dedicated Ruby 4.1 Ractor.
			class Ractor < Generic
				# Initialize a Ractor executor.
				#
				# @parameter delegate [Interface(:call)] A shareable HTTP application.
				def initialize(delegate)
					unless self.class.supported?
						raise NotImplementedError, "Ractor execution requires the Ruby head/4.1 Ractor API."
					end
					
					unless ::Ractor.shareable?(delegate)
						raise ArgumentError, "The Ractor application must be shareable."
					end
					
					# Protocol::HTTP applications construct headers inside the worker, so the
					# default policy must be visible from non-main Ractors:
					::Ractor.make_shareable(::Protocol::HTTP::Headers::POLICY)
					
					super
				end
				
				# @returns [Boolean] Whether the required Ractor API is available.
				def self.supported?
					defined?(::Ractor) && ::Ractor.method_defined?(:join) && ::Ractor.method_defined?(:value)
				end
				
				private
				
				def spawn(worker_streams)
					worker = ::Ractor.new(@delegate, worker_streams, name: "protocol-http-executor") do |application, streams|
						Protocol::HTTP::Executor::Worker.run(application, streams)
					end
					
					# Ractor arguments receive duplicated descriptors; close this context's copies:
					worker_streams.each(&:close)
					
					return worker
				end
			end
		end
	end
end
