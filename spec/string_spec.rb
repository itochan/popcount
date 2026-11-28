# frozen_string_literal: true

require 'open3'
require 'rbconfig'

RSpec.describe String do
  # Reference implementation: count the "1"s in the bit string of the bytes.
  def reference(str)
    str.unpack1('B*').count('1')
  end

  %i[popcount popcount_cpu popcount_table].each do |method|
    describe "##{method}" do
      it 'returns 0 for an empty string' do
        expect(''.public_send(method)).to eq 0
      end

      it 'counts the bits of "Ruby"' do
        expect('Ruby'.public_send(method)).to eq 16
      end

      it 'counts every byte for lengths 0 to 33, around multiples of 8' do
        strings = (0..33).map { |len| Random.new(len).bytes(len) }
        expect(strings.map(&method)).to eq(strings.map { |str| reference(str) })
      end

      it 'counts all-ones bytes' do
        expect(("\xFF".b * 17).public_send(method)).to eq 17 * 8
      end

      it 'counts bytes, not characters' do
        expect('あいう'.public_send(method)).to eq reference('あいう')
      end

      it 'counts a large string' do
        str = Random.new(1).bytes((1 << 20) + 3)
        expect(str.public_send(method)).to eq reference(str)
      end
    end
  end

  # Load-time behavior, so it needs a fresh process.
  it 'keeps an existing String#popcount and warns at load time', :aggregate_failures do
    code = 'class String; def popcount = :mine; end; require "popcount"; p "a".popcount'
    stdout, stderr, = Open3.capture3(RbConfig.ruby, '-I', File.expand_path('../lib', __dir__), '-e', code)
    expect(stdout).to eq ":mine\n"
    expect(stderr).to include('String#popcount is already defined')
  end
end
