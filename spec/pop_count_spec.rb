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

    it 'warns once per method with -W:deprecated, only for classes with bit_count' do
      expect(run_ruby(code, '-W:deprecated')[1].lines).to eq warnings
    end

    it "is silent by default and keeps counting with this gem's routines", :aggregate_failures do
      stdout, stderr = run_ruby(code)
      expect(stderr).to eq ''
      expect(stdout).to eq "16\n"
    end
  end
end
