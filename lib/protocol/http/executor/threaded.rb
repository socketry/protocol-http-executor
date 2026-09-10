# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

module Protocol
	module HTTP
		module Executor
			# Executes each request in a dedicated native thread.
			class Threaded < Generic
				private
				
				def spawn(worker_streams, codec)
					application = @delegate
					
					return Thread.new(application, worker_streams, codec) do |delegate, streams, codec|
						Worker.run(delegate, streams, codec)
					end
				end
			end
		end
	end
end
