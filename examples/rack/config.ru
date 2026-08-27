# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "rack/request"

# A minimal Rack application which can be shared with a worker Ractor.
module RackApplication
	module_function
	
	def call(environment)
		request = Rack::Request.new(environment)
		body = "Hello World from Rack at #{request.path_info}!\n"
		
		return [
			200,
			{
				"content-type" => "text/plain",
				"content-length" => body.bytesize.to_s,
			},
			[body],
		]
	end
	
	def close
	end
end

run RackApplication
