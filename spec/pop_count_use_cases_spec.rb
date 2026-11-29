# frozen_string_literal: true

require 'ipaddr'
require 'tempfile'

# Real-world uses of the popcount methods, across String, Integer and
# IO::Buffer. Each example checks against an answer known without counting
# bits: a documented value, a mathematical fact, or the number of bits the
# data was built from.
RSpec.describe PopCount do
  # IO::Buffer itself warns that it is experimental; that warning is Ruby's.
  around do |example|
    experimental = Warning[:experimental]
    Warning[:experimental] = false
    example.run
  ensure
    Warning[:experimental] = experimental
  end

  describe 'Hamming distance' do
    it 'finds near-duplicate 64-bit hashes (e.g. SimHash) by the popcount of their XOR' do
      query = 0xDEAD_BEEF_DEAD_BEEF
      candidates = { same: query, near: query ^ 0b1010, far: query ^ ((2**64) - 1) }
      expect(candidates.transform_values { |hash| (query ^ hash).popcount }).to eq(same: 0, near: 2, far: 64)
    end

    it 'compares two byte strings' do
      a = "\x00\xFF\x0F\xAA".b
      b = "\xFF\xFF\x00\x55".b
      xor = a.bytes.zip(b.bytes).map { |x, y| x ^ y }.pack('C*')
      expect(xor.popcount).to eq 8 + 0 + 4 + 8
    end
  end

  describe 'bitmaps' do
    # https://redis.io/docs/latest/commands/bitcount/
    it 'matches the Redis BITCOUNT example ("foobar" has 26 set bits)', :aggregate_failures do
      expect('foobar'.popcount).to eq 26
      expect('foobar'.byteslice(0, 1).popcount).to eq 4
      expect('foobar'.byteslice(1, 1).popcount).to eq 6
    end

    it 'counts the members of a set stored as a mutable bitmap' do
      members = [0, 3, 8, 15, 63, 64, 1000, 1007]
      bitmap = "\0".b * 126
      members.each { |i| bitmap.setbyte(i / 8, bitmap.getbyte(i / 8) | (0x80 >> (i % 8))) }
      expect(bitmap.popcount).to eq members.size
    end

    # Bit i is set when i is prime; there are 1229 primes below 10,000.
    it 'counts the primes in a sieve of Eratosthenes' do
      limit = 10_000
      composite = Array.new(limit, false).fill(true, 0, 2)
      (2..Integer.sqrt(limit - 1)).each { |i| (i * i).step(limit - 1, i) { |j| composite[j] = true } }
      expect([composite.map { |c| c ? '0' : '1' }.join].pack('b*').popcount).to eq 1229
    end

    # Square a1 is bit 0 and h8 is bit 63, so the black pieces need a Bignum
    # on 64-bit platforms (Fixnums stop at 2**62).
    it 'counts the pieces on a chess bitboard', :aggregate_failures do
      white = 0x0000_0000_0000_FFFF
      black = 0xFFFF_0000_0000_0000
      expect(black.popcount).to eq 16
      expect((white | black).popcount).to eq 32
    end
  end

  describe 'network masks' do
    it 'gives the prefix length of every IPv4 netmask, as an Integer and as packed bytes', :aggregate_failures do
      masks = (0..32).map { |len| IPAddr.new('255.255.255.255').mask(len) }
      expect(masks.map { |mask| mask.to_i.popcount }).to eq (0..32).to_a
      expect(masks.map { |mask| mask.hton.popcount }).to eq (0..32).to_a
    end

    it 'gives the prefix length of every IPv6 netmask, as an Integer and as packed bytes', :aggregate_failures do
      masks = (0..128).map { |len| IPAddr.new('ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff').mask(len) }
      expect(masks.map { |mask| mask.to_i.popcount }).to eq (0..128).to_a
      expect(masks.map { |mask| mask.hton.popcount }).to eq (0..128).to_a
    end
  end

  describe 'flags and bit tricks' do
    it 'counts the permission bits of a file mode' do
      expect([0o755, 0o644, 0o600, 0o4755, 0o777].map(&:popcount)).to eq [7, 4, 2, 8, 9]
    end

    it 'counts the options set on a Regexp' do
      expect([//, //i, //im, //imx].map { |re| re.options.popcount }).to eq [0, 1, 2, 3]
    end

    it 'tells whether an Integer is a power of two' do
      expect((1..1024).select { |n| n.popcount == 1 }).to eq((0..10).map { |i| 2**i })
    end

    it 'gives the even parity bit of each byte' do
      # "A" = 0b1000001, "C" = 0b1000011, "7" = 0b0110111
      expect('AC7'.each_byte.map { |byte| byte.popcount % 2 }).to eq [0, 1, 1]
    end
  end

  describe 'binary files' do
    # 4096 bytes of 0xFF and 5 bytes of 0x0F
    let(:bits) { (4096 * 8) + (5 * 4) }
    let(:file) do
      Tempfile.create(%w[bitmap .bin], binmode: true).tap do |f|
        f.write(("\xFF".b * 4096) + ("\x0F".b * 5))
        f.flush
      end
    end

    after do
      file.close
      File.unlink(file.path)
    end

    it 'counts a file read with File.binread' do
      expect(File.binread(file.path).popcount).to eq bits
    end

    it 'counts a file mapped with IO::Buffer.map, and a region of it, without reading it into a String',
       :aggregate_failures do
      buffer = IO::Buffer.map(file, nil, 0, IO::Buffer::READONLY)
      expect(buffer.popcount).to eq bits
      expect(buffer.slice(4094, 7).popcount).to eq 16 + 20
    ensure
      buffer&.free # Windows cannot delete a mapped file
    end
  end

  describe 'packed numbers' do
    let(:numbers) do
      [0, 1, 0xFF, (2**32) - 1, 2**62, (2**64) - 1, *Array.new(10) { |i| Random.new(i).rand(2**64) }]
    end

    it 'counts an Integer the same as its packed bytes in either byte order', :aggregate_failures do
      expect(numbers.map { |n| [n].pack('Q<').popcount }).to eq numbers.map(&:popcount)
      expect(numbers.map { |n| [n].pack('Q>').popcount }).to eq numbers.map(&:popcount)
    end

    it 'counts an Integer the same as an IO::Buffer it is written into' do
      buffers = numbers.map { |n| IO::Buffer.new(8).tap { |buffer| buffer.set_value(:u64, 0, n) } }
      expect(buffers.map(&:popcount)).to eq numbers.map(&:popcount)
    end
  end

  # The extension declares itself Ractor-safe, so workers can count in parallel.
  # Ractor#take became Ractor#value in Ruby 4.0.
  describe 'Ractor workers' do
    let(:code) do
      <<~CODE
        require "popcount"
        Warning[:experimental] = false
        ractors = 4.times.map { |i| Ractor.new(i) { |n| ("\\xFF".b * (n + 1)).popcount + (2**64 - 1).popcount } }
        p ractors.map { |r| r.respond_to?(:value) ? r.value : r.take }
      CODE
    end

    it 'count in parallel' do
      expect(run_ruby(code).first).to eq "[72, 80, 88, 96]\n"
    end
  end
end
