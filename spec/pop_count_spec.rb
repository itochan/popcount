# frozen_string_literal: true

require 'open3'
require 'rbconfig'

RSpec.describe PopCount do
  describe '::CPU_IMPLEMENTATION' do
    it 'names the routine behind #popcount' do
      expect(described_class::CPU_IMPLEMENTATION).to eq('popcnt').or eq('builtin').or eq('table')
    end
  end

  # On x86 this process normally uses POPCNT, so the fallback path is checked
  # in a fresh process (the choice is made once, at load time).
  context 'with POPCOUNT_DISABLE_POPCNT set' do
    let(:code) do
      <<~RUBY
        require "popcount"
        strings = (0..33).map { |len| Random.new(len).bytes(len) }
        ok = strings.all? { |s| s.popcount == s.unpack1("B*").count("1") } &&
             [2**64 - 1, 2**100 + 5].all? { |n| n.popcount == n.to_s(2).count("1") }
        print PopCount::CPU_IMPLEMENTATION, " ", ok
      RUBY
    end

    it 'falls back to the plain builtin and still counts correctly' do
      env = { 'POPCOUNT_DISABLE_POPCNT' => '1' }
      stdout, = Open3.capture3(env, RbConfig.ruby, '-I', File.expand_path('../lib', __dir__), '-e', code)
      expect(stdout).to match(/\A(builtin|table) true\z/)
    end
  end
end
