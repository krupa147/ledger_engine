# frozen_string_literal: true

# Runs the whole suite, including the one deliberately failing test.
#   ruby test/run_all.rb           -> expect exactly 1 failure (known_failures/)
#   GREEN=1 ruby test/run_all.rb   -> everything except known_failures/, expect 0
patterns = %w[unit invariants criteria].map { File.join(__dir__, _1, "**", "*_test.rb") }
patterns << File.join(__dir__, "*_test.rb")
patterns << File.join(__dir__, "known_failures", "**", "*_test.rb") unless ENV["GREEN"]
Dir[*patterns].sort.each { require _1 }
