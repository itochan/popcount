# frozen_string_literal: true

# Compares String#popcount (the routine in PopCount::CPU_IMPLEMENTATION) with
# String#popcount_table.
# Run with `bundle exec rake bench`; prints a Markdown table.

require 'popcount'
require 'rbconfig'

METHODS = %i[popcount popcount_table].freeze
SIZES = { '16 B' => 16, '1 KiB' => 1024, '1 MiB' => 1 << 20 }.freeze
BYTES_PER_RUN = 256 << 20 # process about 256 MiB per method and size

def measure(str, method, iterations)
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  iterations.times { str.public_send(method) }
  Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
end

puts "#{RUBY_DESCRIPTION} (#{RbConfig::CONFIG['host_cpu']}), popcount uses #{PopCount::CPU_IMPLEMENTATION}"
puts
puts '| size | popcount (GiB/s) | popcount_table (GiB/s) | speedup |'
puts '|---|---:|---:|---:|'
SIZES.each do |label, size|
  str = Random.new(1).bytes(size)
  iterations = [BYTES_PER_RUN / size, 1].max
  throughput = METHODS.to_h do |method|
    measure(str, method, iterations / 10) # warm up
    [method, size * iterations / measure(str, method, iterations) / (1 << 30)]
  end
  speedup = throughput[:popcount] / throughput[:popcount_table]
  puts format('| %<label>s | %<cpu>.2f | %<table>.2f | %<speedup>.1fx |',
              label:, cpu: throughput[:popcount], table: throughput[:popcount_table], speedup:)
end
