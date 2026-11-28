# frozen_string_literal: true

require 'popcount'
require_relative 'support/ruby_process'

RSpec.configure do |config|
  config.example_status_persistence_file_path = '.rspec_status'
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  config.include RubyProcess
end
