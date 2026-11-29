# frozen_string_literal: true

RSpec.describe PopCount do
  popcnt_expected = !ENV.fetch('POPCOUNT_EXPECT_POPCNT', '').empty?
  popcnt_disabled = !ENV.fetch('POPCOUNT_DISABLE_POPCNT', '').empty?

  describe '::CPU_IMPLEMENTATION' do
    it 'is a frozen diagnostic name' do
      expect(described_class::CPU_IMPLEMENTATION).to be_a(String).and be_frozen
    end

    # This repository's CI sets POPCOUNT_EXPECT_POPCNT on x86_64, then runs the
    # whole suite again with POPCOUNT_DISABLE_POPCNT.
    it 'is "popcnt" when POPCOUNT_EXPECT_POPCNT is set', if: popcnt_expected && !popcnt_disabled do
      expect(described_class::CPU_IMPLEMENTATION).to eq 'popcnt'
    end

    it 'is the plain builtin when POPCOUNT_DISABLE_POPCNT is set', if: popcnt_disabled do
      expect(described_class::CPU_IMPLEMENTATION).to eq 'builtin'
    end
  end

  # Ruby 4.1 adds a built-in bit_count. Defining String#bit_count before loading
  # the gem simulates that on any Ruby; Integer warns only on a Ruby that really
  # has Integer#bit_count (ruby-head in CI).
  describe 'deprecation when a class has a built-in bit_count' do
    let(:code) do
      <<~RUBY
        class String; def bit_count = :core; end
        require "popcount"
        3.times { "Ruby".popcount; "Ruby".popcount_cpu; "Ruby".popcount_table; 255.popcount }
        p "Ruby".popcount
      RUBY
    end
    let(:warnings) do
      expected = POPCOUNT_METHODS.map { |method| ['String', method] }
      expected << %w[Integer popcount] if Integer.method_defined?(:bit_count)
      expected.map do |klass, method|
        "-e:3: warning: #{klass}##{method} is deprecated; use #{klass}#bit_count (built in since Ruby 4.1)\n"
      end
    end

    # Only this gem's warnings are compared: -W:deprecated (or RUBYOPT) can
    # also surface unrelated warnings, e.g. from bundler/setup on ruby-head.
    def popcount_warnings(stderr)
      stderr.lines.grep(/#popcount\w* is deprecated/)
    end

    it 'warns once per method with -W:deprecated, only for classes with bit_count' do
      expect(popcount_warnings(run_ruby(code, '-W:deprecated')[1])).to eq warnings
    end

    it "is silent by default and keeps counting with this gem's routines", :aggregate_failures do
      stdout, stderr = run_ruby(code)
      expect(popcount_warnings(stderr)).to be_empty
      expect(stdout).to eq "16\n"
    end

    context 'when one of the methods was already defined' do
      let(:code) do
        <<~RUBY
          class String; def bit_count = :core; def popcount = :mine; end
          require "popcount"
          3.times { "Ruby".popcount; "Ruby".popcount_cpu; "Ruby".popcount_table }
        RUBY
      end
      let(:warnings) do
        %w[popcount_cpu popcount_table].map do |method|
          "-e:3: warning: String##{method} is deprecated; use String#bit_count (built in since Ruby 4.1)\n"
        end
      end

      it 'warns only for the methods it defined' do
        expect(popcount_warnings(run_ruby(code, '-W:deprecated')[1])).to eq warnings
      end
    end

    it 'ignores a private bit_count (e.g. a top-level def on Ruby < 4.1)', unless: String.method_defined?(:bit_count) do
      _, stderr = run_ruby('def bit_count(x) = 0; require "popcount"; "a".popcount', '-W:deprecated')
      expect(popcount_warnings(stderr)).to be_empty
    end
  end
end
