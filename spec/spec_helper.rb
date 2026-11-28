# frozen_string_literal: true

require 'popcount'

# The methods defined on every supported receiver (String, Integer, IO::Buffer).
POPCOUNT_METHODS = %i[popcount popcount_cpu popcount_table].freeze

RSpec.configure do |config|
  config.example_status_persistence_file_path = '.rspec_status'
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
end
