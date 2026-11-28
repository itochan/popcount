# frozen_string_literal: true

require 'popcount'

# The methods defined on every supported receiver class.
POPCOUNT_METHODS = %i[popcount popcount_cpu popcount_table].freeze

# Pure-Ruby reference: count the "1"s in the bit string of the bytes.
module ReferencePopcount
  def reference_popcount(bytes)
    bytes.unpack1('B*').count('1')
  end
end

RSpec.configure do |config|
  config.example_status_persistence_file_path = '.rspec_status'
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  config.include ReferencePopcount
end
