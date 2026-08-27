# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/request"
require "protocol/http/peer"

module Protocol
	module HTTP
		module Executor
			# A reconstructed request owned by the execution context.
			class Request < ::Protocol::HTTP::Request
				# Initialize a reconstructed request.
				#
				# @parameter description [Hash] The serialized request description.
				# @parameter endpoint [Transport::Endpoint] The worker transport endpoint.
				def initialize(description, endpoint)
					@peer = if address = description[:peer]
						::Protocol::HTTP::Peer.new(address)
					end
					
					headers = ::Protocol::HTTP::Headers[description[:headers]]
					if trailers = description[:trailers]
						headers.trailer!
						trailers.each{|key, value| headers.add(key, value, trailer: true)}
					end
					
					body = if metadata = description[:body]
						Body::Input.new(endpoint.input, headers, metadata)
					end
					
					interim_response = proc do |status, interim_headers|
						fields = ::Protocol::HTTP::Headers[interim_headers].header.to_a
						endpoint.control.write(:interim_response, [status, fields])
					end
					
					super(
						description[:scheme],
						description[:authority],
						description[:method],
						description[:path],
						description[:version],
						headers,
						body,
						description[:protocol],
						interim_response,
					)
				end
				
				# @attribute [Protocol::HTTP::Peer | Nil] The reconstructed remote peer.
				attr :peer
			end
		end
	end
end
