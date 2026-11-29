# frozen_string_literal: true

require 'open3'
require 'popcount'
require 'rbconfig'

# The methods defined on every supported receiver class.
POPCOUNT_METHODS = %i[popcount popcount_cpu popcount_table].freeze

# Pure-Ruby reference: count the "1"s in the bit string of the bytes.
module ReferencePopcount
  def reference_popcount(bytes)
    bytes.unpack1('B*').count('1')
  end
end

# Load-time behavior (warnings, method detection) needs a fresh Ruby process.
module RubySubprocess
  LIB = File.expand_path('../lib', __dir__)

  # Returns [stdout, stderr] of `ruby *flags -I lib -e code`.
  def run_ruby(code, *flags)
    Open3.capture3(RbConfig.ruby, *flags, '-I', LIB, '-e', code).first(2)
  end
end

RSpec.configure do |config|
  config.example_status_persistence_file_path = '.rspec_status'
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  config.include ReferencePopcount
  config.include RubySubprocess
end
