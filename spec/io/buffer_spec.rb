# frozen_string_literal: true

require 'tempfile'

RSpec.describe IO::Buffer do
  # IO::Buffer itself warns that it is experimental; that warning is Ruby's.
  around do |example|
    experimental = Warning[:experimental]
    Warning[:experimental] = false
    example.run
  ensure
    Warning[:experimental] = experimental
  end

  def reference(buffer)
    buffer.get_string.unpack1('B*').count('1')
  end

  def with_mapped_buffer(bytes)
    Tempfile.create(['popcount', '.bin'], binmode: true) do |file|
      file.write(bytes)
      file.flush
      yield described_class.map(file, nil, 0, described_class::READONLY)
    end
  end

  POPCOUNT_METHODS.each do |method|
    describe "##{method}" do
      it 'returns 0 for an empty buffer' do
        expect(described_class.new(0).public_send(method)).to eq 0
      end

      it 'counts the bytes of a buffer for a String' do
        expect(described_class.for('Ruby').public_send(method)).to eq 16
      end

      it 'counts every byte for lengths 0 to 33, around multiples of 8' do
        buffers = (0..33).map { |len| described_class.for(Random.new(len).bytes(len)) }
        expect(buffers.map(&method)).to eq(buffers.map { |buffer| reference(buffer) })
      end

      it 'counts only the bytes of a slice' do
        expect(described_class.for("\xFF\x00\x0F\xFF".b).slice(1, 2).public_send(method)).to eq 4
      end

      it 'counts a buffer mapped from a file' do
        with_mapped_buffer(Random.new(1).bytes(4099)) do |buffer|
          expect(buffer.public_send(method)).to eq reference(buffer)
        end
      end
    end
  end
end
