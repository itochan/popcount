# frozen_string_literal: true

require 'mkmf'

# Export only Init_popcount (marked RUBY_FUNC_EXPORTED in popcount.c).
append_cflags('-fvisibility=hidden')

# IO::Buffer#popcount needs IO::Buffer's C interface (Ruby marks it experimental).
have_func('rb_io_buffer_get_bytes_for_reading', 'ruby/io/buffer.h')

# x86: also build a POPCNT variant and pick it at load time when the CPU has
# POPCNT, without requiring it (-mpopcnt would break pre-2008 CPUs).
popcnt_dispatch = checking_for('x86 POPCNT runtime dispatch') do
  try_link(<<~C)
    #include <ruby.h>
    #if !defined(__x86_64__) && !defined(__i386__)
    #error not x86
    #endif
    #ifndef HAVE_BUILTIN___BUILTIN_POPCOUNTLL
    #error the POPCNT variant needs HAVE_BUILTIN___BUILTIN_POPCOUNTLL from Ruby configure
    #endif
    __attribute__((target("popcnt"))) static int f(unsigned long long x) { return __builtin_popcountll(x); }
    int main(void) { __builtin_cpu_init(); return __builtin_cpu_supports("popcnt") ? f(1) : 0; }
  C
end
$defs.push('-DHAVE_POPCNT_DISPATCH') if popcnt_dispatch # rubocop:disable Style/GlobalVars -- mkmf's interface for defines

# Ruby 4.1 adds a built-in bit_count; popcount.c then deprecates this gem's
# methods on that class. This script runs in a fresh process of the Ruby being
# built for, but RUBYOPT (e.g. -r) can still load Ruby code first, so only a
# bit_count implemented in C (no source_location) counts; one that a library or
# backport defines in Ruby on an older Ruby does not.
{ 'STRING' => String, 'INTEGER' => Integer, 'IO_BUFFER' => IO::Buffer }.each do |name, klass|
  builtin = checking_for("built-in #{klass}#bit_count") do
    klass.method_defined?(:bit_count) && klass.instance_method(:bit_count).source_location.nil?
  end
  $defs.push("-DBUILTIN_#{name}_BIT_COUNT=#{builtin ? 1 : 0}") # rubocop:disable Style/GlobalVars
end

# `rake compile -- --enable-werror` (CI) or `gem install popcount -- --enable-werror`.
# Added after the probes above: a warning in a probe would otherwise silently
# drop that feature instead of failing the build. Not append_cflags: it silently
# skips a flag whose test compile fails, which would leave CI without -Werror.
if enable_config('werror', false)
  werror = checking_for('whether -Werror is accepted as CFLAGS') { try_cflags('-Werror') }
  abort '--enable-werror: the compiler rejected -Werror; see mkmf.log' unless werror
  $CFLAGS << ' -Werror' # rubocop:disable Style/GlobalVars -- mkmf's interface for compiler flags
end

create_makefile('popcount/popcount')
