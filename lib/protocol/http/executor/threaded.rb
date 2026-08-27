# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

module Protocol
	module HTTP
		module Executor
			# Executes each request in a dedicated native thread.
			class Threaded < Generic
				private
				
				def spawn(worker_streams)
					application = @delegate
					
					return Thread.new(application, worker_streams) do |delegate, streams|
						Worker.run(delegate, streams)
					end
				end
			end
		end
	end
end
