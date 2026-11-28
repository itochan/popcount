# frozen_string_literal: true

require 'mkmf'

append_cflags('-fvisibility=hidden')
# CI sets POPCOUNT_WERROR to keep the extension free of compiler warnings.
append_cflags('-Werror') if ENV['POPCOUNT_WERROR']

create_makefile('popcount/popcount')
