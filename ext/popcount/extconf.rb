# frozen_string_literal: true

require 'mkmf'

# Export only Init_popcount (marked RUBY_FUNC_EXPORTED in popcount.c).
append_cflags('-fvisibility=hidden')
# `rake compile -- --enable-werror` (CI) or `gem install popcount -- --enable-werror`
append_cflags('-Werror') if enable_config('werror', false)

# IO::Buffer#popcount needs IO::Buffer's C interface (Ruby marks it experimental).
have_func('rb_io_buffer_get_bytes_for_reading', 'ruby/io/buffer.h')

create_makefile('popcount/popcount')
