# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

source "https://rubygems.org"

gemspec

group :maintenance, optional: true do
	gem "bake-modernize"
	gem "bake-gem"
	gem "bake-releases"
	gem "agent-context"
	gem "utopia-project", "~> 0.18"
	gem "decode"
end

group :development do
	gem "async-http"
	gem "falcon"
	gem "protocol-rack"
	gem "rack", git: "https://github.com/rack/rack"
end

group :test do
	gem "covered"
	gem "sus"
	gem "rubocop"
	gem "rubocop-md"
	gem "rubocop-socketry"
	gem "sus-fixtures-async"
	gem "bake-test"
end
