# frozen_string_literal: true

RSpec.describe Integer do
  # Fixnum/Bignum boundaries on 32-bit-long (Windows) and 64-bit-long platforms,
  # plus random values of growing size.
  let(:values) do
    boundaries = [30, 31, 32, 62, 63, 64, 1000].flat_map do |bits|
      [(2**bits) - 1, 2**bits, (2**bits) + 1]
    end
    random = Array.new(20) { |i| Random.new(i).rand(2**(i * 50)) }
    [0, 1, 2, 3, 255, 256, *boundaries, *random]
  end

  POPCOUNT_METHODS.each do |method|
    describe "##{method}" do
      it 'returns 0 for 0' do
        expect(0.public_send(method)).to eq 0
      end

      it 'counts the bits around the Fixnum/Bignum boundaries and of random values' do
        expect(values.map(&method)).to eq(values.map { |n| n.to_s(2).count('1') })
      end

      it 'counts single bits and all-ones values of every width up to 200 bits', :aggregate_failures do
        widths = (0..200).to_a
        expect(widths.map { |width| (2**width).public_send(method) }).to all(eq 1)
        expect(widths.map { |width| ((2**width) - 1).public_send(method) }).to eq widths
      end

      it 'counts a Bignum of a million bits' do
        expect(((2**1_000_000) - 1).public_send(method)).to eq 1_000_000
      end

      it 'takes no arguments' do
        expect { 255.public_send(method, 1) }.to raise_error(ArgumentError)
      end

      it 'raises ArgumentError for a negative Fixnum' do
        expect { -1.public_send(method) }.to raise_error(ArgumentError, /negative/)
      end

      it 'raises ArgumentError for a negative Bignum' do
        expect { (-(2**100)).public_send(method) }.to raise_error(ArgumentError, /negative/)
      end
    end
  end

  # Ruby 4.1+ (ruby-head in CI): the built-in method must give the same counts.
  it 'agrees with the built-in Integer#bit_count', if: described_class.method_defined?(:bit_count) do
    expect(values.map(&:popcount)).to eq(values.map(&:bit_count))
  end
end
