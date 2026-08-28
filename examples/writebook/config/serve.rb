# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

require "protocol/http/executor"
require "protocol/rack"

writebook_path = File.expand_path(ENV.fetch("WRITEBOOK_PATH"))
backend = ENV.fetch("BACKEND", "Ractored")

ENV["RAILS_ENV"] ||= "production"
ENV["SECRET_KEY_BASE_DUMMY"] ||= "1"
ENV["DISABLE_SSL"] ||= "1"

require File.join(writebook_path, "config/environment")

Rails.application.load_server

rack_application = case backend
when "Inline", "Threaded"
	Rails.application
when "Ractored"
	Rails.application.ractorize! unless Rails.application.frozen?
	
	# Database operations are dispatched to the main Ractor by Writebook's
	# Ractor patches. Each request Ractor still needs its own empty handler for
	# Active Record's request lifecycle hooks.
	require "ractor/dispatch"
	Ractor::Dispatch.main
	
	rails_application = Rails.application
	Ractor.shareable_proc do |environment|
		ActiveRecord::Base.connection_handler = ActiveRecord::ConnectionAdapters::ConnectionHandler.new
		rails_application.call(environment)
	end
else
	raise ArgumentError, "Unknown BACKEND: #{backend.inspect}!"
end

application = Protocol::Rack::Adapter.new(rack_application)

# Bridge the Protocol::HTTP middleware lifecycle to the Rack application.
def application.close
end

application = case backend
when "Inline"
	application
when "Threaded"
	Protocol::HTTP::Executor::Threaded.new(application)
when "Ractored"
	Ractor.make_shareable(Protocol::Rack::Response::HOP_HEADERS)
	Ractor.make_shareable(application)
	Protocol::HTTP::Executor::Ractored.new(application)
end

run application
