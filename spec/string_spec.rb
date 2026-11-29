# frozen_string_literal: true

RSpec.describe String do
  # Lengths 0 to 33 cover the tail handling around multiples of 8.
  let(:strings) { (0..33).map { |len| Random.new(len).bytes(len) } }

  POPCOUNT_METHODS.each do |method|
    describe "##{method}" do
      it 'returns 0 for an empty string' do
        expect(''.public_send(method)).to eq 0
      end

      it 'counts the bits of "Ruby"' do
        expect('Ruby'.public_send(method)).to eq 16
      end

      it 'counts every byte for lengths 0 to 33, around multiples of 8' do
        expect(strings.map(&method)).to eq(strings.map { |str| reference_popcount(str) })
      end

      it 'counts all-ones bytes' do
        expect(("\xFF".b * 17).public_send(method)).to eq 17 * 8
      end

      it 'counts bytes, not characters' do
        expect('あいう'.public_send(method)).to eq reference_popcount('あいう')
      end

      it 'counts the same bytes in any encoding, even an invalid one' do
        bytes = "\xE3\x81\x82\xFF\x00".b
        encoded = [Encoding::UTF_8, Encoding::UTF_16LE, Encoding::Shift_JIS, Encoding::US_ASCII].map do |encoding|
          bytes.dup.force_encoding(encoding)
        end
        expect(encoded.map(&method)).to all(eq reference_popcount(bytes))
      end

      it 'returns 0 for NUL bytes' do
        expect(("\0" * 100).public_send(method)).to eq 0
      end

      # A long substring shares its parent's buffer, so it can start at any address.
      it 'counts substrings starting at every byte offset' do
        str = Random.new(2).bytes(256)
        subs = (0..15).map { |offset| str.byteslice(offset, 100) }
        expect(subs.map(&method)).to eq(subs.map { |sub| reference_popcount(sub) })
      end

      it 'counts an instance of a String subclass' do
        expect(Class.new(described_class).new('Ruby').public_send(method)).to eq 16
      end

      it 'takes no arguments' do
        expect { 'Ruby'.public_send(method, 1) }.to raise_error(ArgumentError)
      end

      it 'counts a large string' do
        str = Random.new(1).bytes((1 << 20) + 3)
        expect(str.public_send(method)).to eq reference_popcount(str)
      end
    end
  end

  it 'keeps an existing String#popcount and warns at load time', :aggregate_failures do
    stdout, stderr = run_ruby('class String; def popcount = :mine; end; require "popcount"; p "a".popcount')
    expect(stdout).to eq ":mine\n"
    expect(stderr).to include('String#popcount is already defined')
  end

  it 'is still defined when only a private method of that name exists (e.g. a top-level def)' do
    stdout, = run_ruby('def popcount(x) = 0; require "popcount"; p "Ruby".popcount')
    expect(stdout).to eq "16\n"
  end

  # Ruby 4.1+ (ruby-head in CI): the built-in method must give the same counts.
  it 'agrees with the built-in String#bit_count', if: described_class.method_defined?(:bit_count) do
    expect(strings.map(&:popcount)).to eq(strings.map(&:bit_count))
  end
end
