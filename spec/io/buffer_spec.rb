# frozen_string_literal: true

RSpec.describe IO::Buffer do
  # Lengths 0 to 33 cover the tail handling around multiples of 8.
  let(:buffers) { (0..33).map { |len| described_class.for(Random.new(len).bytes(len)) } }

  # IO::Buffer itself warns that it is experimental; that warning is Ruby's.
  around do |example|
    experimental = Warning[:experimental]
    Warning[:experimental] = false
    example.run
  ensure
    Warning[:experimental] = experimental
  end

  # The methods are only defined when extconf.rb finds IO::Buffer's experimental
  # C API. Every supported Ruby (>= 3.3) has it, so a missing method means the
  # probe failed. Fail here, once, and leave out the examples of missing methods
  # so their NoMethodErrors don't bury this failure.
  it 'is defined (extconf.rb found the IO::Buffer C API)' do
    expect(POPCOUNT_METHODS.reject { |method| described_class.method_defined?(method) }).to be_empty
  end

  POPCOUNT_METHODS.each do |method|
    describe "##{method}", if: described_class.method_defined?(method) do
      it 'returns 0 for an empty buffer' do
        expect(described_class.new(0).public_send(method)).to eq 0
      end

      # A freed buffer has no memory either; Ruby reports it as NULL and size 0.
      it 'returns 0 for a freed buffer' do
        expect(described_class.new(8).tap(&:free).public_send(method)).to eq 0
      end

      it 'counts the bytes of a buffer for a String' do
        expect(described_class.for('Ruby').public_send(method)).to eq 16
      end

      it 'counts every byte for lengths 0 to 33, around multiples of 8' do
        expect(buffers.map(&method)).to eq(buffers.map { |buffer| reference_popcount(buffer.get_string) })
      end

      it 'counts only the bytes of a slice' do
        expect(described_class.for("\xFF\x00\x0F\xFF".b).slice(1, 2).public_send(method)).to eq 4
      end

      it 'counts a memory-mapped buffer' do
        bytes = Random.new(1).bytes(4099)
        buffer = described_class.new(bytes.bytesize, described_class::MAPPED).tap { |b| b.set_string(bytes) }
        expect(buffer.public_send(method)).to eq reference_popcount(bytes)
      end
    end
  end

  # Ruby 4.1+ (ruby-head in CI): the built-in method must give the same counts.
  it 'agrees with the built-in IO::Buffer#bit_count',
     if: described_class.method_defined?(:bit_count) && described_class.method_defined?(:popcount) do
    expect(buffers.map(&:popcount)).to eq(buffers.map(&:bit_count))
  end
end
