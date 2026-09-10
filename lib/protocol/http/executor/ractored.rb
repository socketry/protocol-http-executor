# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

module Protocol
	module HTTP
		module Executor
			# Executes each request in a dedicated Ruby 4.1 Ractor.
			class Ractored < Generic
				CODEC = Codec::Marshal
				
				# Initialize a Ractored executor.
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
				
				def spawn(worker_streams, codec)
					descriptors = worker_streams.map(&:fileno).freeze
					worker = ::Ractor.new(@delegate, descriptors, codec, name: "protocol-http-executor") do |application, descriptors, codec|
						Protocol::HTTP::Executor::Worker.run(application, descriptors.map{|descriptor| ::Socket.for_fd(descriptor)}, codec)
					end
					
					# The worker now owns the descriptors. Close these wrappers without closing
					# the underlying descriptors:
					worker_streams.each do |stream|
						stream.autoclose = false
						stream.close
					end
					
					return worker
				end
			end
		end
	end
end
