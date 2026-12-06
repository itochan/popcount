# frozen_string_literal: true

# Compares String#popcount (the routine in PopCount::CPU_IMPLEMENTATION) with
# String#popcount_table and, on Ruby 4.1+, the built-in String#bit_count.
# Run with `bundle exec rake bench`; prints a Markdown table.

require 'popcount'
require 'rbconfig'

# Only a bit_count implemented in C is Ruby's own (as in extconf.rb).
BUILTIN_BIT_COUNT = String.method_defined?(:bit_count) && String.instance_method(:bit_count).source_location.nil?
METHODS = [:popcount, :popcount_table, *(:bit_count if BUILTIN_BIT_COUNT)].freeze
SIZES = { '16 B' => 16, '1 KiB' => 1024, '1 MiB' => 1 << 20 }.freeze
BYTES_PER_RUN = 256 << 20 # process about 256 MiB per method and size

def measure(str, method, iterations)
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  iterations.times { str.public_send(method) }
  Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
end

# Throughput of each method in GiB/s.
def throughputs(str, iterations)
  METHODS.to_h do |method|
    measure(str, method, iterations / 10) # warm up
    [method, str.bytesize * iterations / measure(str, method, iterations) / (1 << 30)]
  end
end

columns = METHODS.map { |method| "#{method} (GiB/s)" }
columns << 'popcount / popcount_table'
columns << 'popcount / bit_count' if BUILTIN_BIT_COUNT

puts "#{RUBY_DESCRIPTION} (#{RbConfig::CONFIG['host_cpu']}), popcount uses #{PopCount::CPU_IMPLEMENTATION}"
puts
puts "| size | #{columns.join(' | ')} |"
puts "|---|#{'---:|' * columns.size}"
SIZES.each do |label, size|
  str = Random.new(1).bytes(size)
  throughput = throughputs(str, [BYTES_PER_RUN / size, 1].max)
  cells = METHODS.map { |method| format('%.2f', throughput[method]) }
  cells << format('%.1fx', throughput[:popcount] / throughput[:popcount_table])
  cells << format('%.1fx', throughput[:popcount] / throughput[:bit_count]) if BUILTIN_BIT_COUNT
  puts "| #{label} | #{cells.join(' | ')} |"
end
