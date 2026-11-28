# frozen_string_literal: true

require_relative 'popcount/version'
require 'popcount/popcount'

# The 0.0.1 API, kept as a deprecated wrapper around String#popcount.
#
#   PopCount.new("Ruby").count # => 16, same as "Ruby".popcount
class PopCount
  @deprecation_warned = false

  class << self
    attr_accessor :deprecation_warned
  end

  def initialize(value)
    unless PopCount.deprecation_warned
      PopCount.deprecation_warned = true
      warn 'PopCount is deprecated; use String#popcount instead', category: :deprecated, uplevel: 1
    end

    @value = String.try_convert(value)
    raise TypeError, "no implicit conversion of #{value.class} into String" unless @value
  end

  def count
    @value.popcount
  end

  def count_cpu
    @value.popcount_cpu
  end
end
