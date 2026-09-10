# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require_relative "executor/version"
require_relative "executor/error"
require_relative "executor/codec"
require_relative "executor/channel"
require_relative "executor/transport"
require_relative "executor/request"
require_relative "executor/body/input"
require_relative "executor/body/output"
require_relative "executor/worker"
require_relative "executor/execution"
require_relative "executor/generic"
require_relative "executor/threaded"
require_relative "executor/ractored"

# @namespace
module Protocol
	# @namespace
	module HTTP
		# Execute HTTP applications in isolated execution contexts.
		module Executor
		end
	end
end
