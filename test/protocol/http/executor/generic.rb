# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"

describe Protocol::HTTP::Executor::Generic do
	it "requires a concrete execution backend" do
		executor = subject.new(Protocol::HTTP::Middleware::Okay)
		
		expect do
			executor.send(:spawn, [], Protocol::HTTP::Executor::Codec::MessagePack)
		end.to raise_exception(NotImplementedError)
	end
end

describe Protocol::HTTP::Executor::Ractored do
	it "rejects unsupported Ruby versions" do
		executor_class = Class.new(subject) do
			def self.supported?
				false
			end
		end
		
		expect do
			executor_class.new(Protocol::HTTP::Middleware::Okay)
		end.to raise_exception(NotImplementedError, message: be =~ /Ruby head\/4.1/)
	end
end
