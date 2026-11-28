# frozen_string_literal: true

require 'mkmf'

# Export only Init_popcount (marked RUBY_FUNC_EXPORTED in popcount.c).
append_cflags('-fvisibility=hidden')
# `rake compile -- --enable-werror` (CI) or `gem install popcount -- --enable-werror`
append_cflags('-Werror') if enable_config('werror', false)

create_makefile('popcount/popcount')
