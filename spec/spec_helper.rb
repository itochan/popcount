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

# Random bytes shared by the String and IO::Buffer specs.
module RandomBytes
  # One string of each length from 0 to 33 bytes. The builtin routine counts
  # 8 bytes at a time and the remaining len % 8 through the lookup table, so
  # these cover that tail around multiples of 8.
  def random_strings_up_to_33_bytes
    (0..33).map { |len| Random.new(len).bytes(len) }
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
  config.include RandomBytes
  config.include RubySubprocess

  # For groups that use IO::Buffer: it warns that it is experimental, and that
  # warning is Ruby's, not this gem's.
  config.around(:each, :silence_experimental_warnings) do |example|
    experimental = Warning[:experimental]
    Warning[:experimental] = false
    example.run
  ensure
    Warning[:experimental] = experimental
  end
end
