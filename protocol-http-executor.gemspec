# frozen_string_literal: true

require_relative "lib/protocol/http/executor/version"

Gem::Specification.new do |spec|
	spec.name = "protocol-http-executor"
	spec.version = Protocol::HTTP::Executor::VERSION
	
	spec.summary = "Execute Protocol::HTTP applications across isolated execution contexts."
	spec.authors = ["Samuel Williams"]
	spec.license = "MIT"
	
	spec.homepage = "https://github.com/socketry/protocol-http-executor"
	
	spec.metadata = {
		"bug_tracker_uri" => "https://github.com/socketry/protocol-http-executor/issues",
		"changelog_uri" => "https://github.com/socketry/protocol-http-executor/blob/main/releases.md",
		"documentation_uri" => "https://socketry.github.io/protocol-http-executor/",
		"source_code_uri" => "https://github.com/socketry/protocol-http-executor.git",
	}
	
	spec.files = Dir.glob(["{context,lib}/**/*", "*.md"], File::FNM_DOTMATCH, base: __dir__)
	
	spec.required_ruby_version = ">= 3.3"
	
	spec.add_dependency "async"
	spec.add_dependency "msgpack", "~> 1.0"
	spec.add_dependency "protocol-http", "~> 0.70"
end
