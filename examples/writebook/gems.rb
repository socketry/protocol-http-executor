# frozen_string_literal: true

# Released under the MIT License.
# Copyright, 2026, by Samuel Williams.

writebook_path = File.expand_path(ENV.fetch("WRITEBOOK_PATH"))
writebook_gemfile = File.join(writebook_path, "Gemfile")

# Kino is part of the upstream comparison, but it is not needed to run Falcon.
contents = File.readlines(writebook_gemfile).reject{|line| line.match?(/^gem "kino"/)}.join
eval_gemfile(writebook_gemfile, contents)

gem "falcon"
gem "protocol-http-executor", path: File.expand_path("../..", __dir__)
gem "protocol-rack"
