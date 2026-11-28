# frozen_string_literal: true

require 'open3'
require 'rbconfig'

# Runs Ruby code in a separate process with this gem on the load path, for
# behavior that happens once per process (load-time and deprecation warnings).
module RubyProcess
  LIB = File.expand_path('../../lib', __dir__)

  def run_ruby(code, *flags)
    Open3.capture3(RbConfig.ruby, *flags, '-I', LIB, '-e', code)
  end
end
