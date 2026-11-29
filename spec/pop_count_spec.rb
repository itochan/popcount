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
  # the gem simulates that on any Ruby; Integer has no bit_count here.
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
      %w[popcount popcount_cpu popcount_table].map do |method|
        "-e:3: warning: String##{method} is deprecated; use String#bit_count (built in since Ruby 4.1)\n"
      end
    end

    it 'warns once per method with -W:deprecated, and only for that class' do
      expect(run_ruby(code, '-W:deprecated')[1].lines).to eq warnings
    end

    it 'is silent by default' do
      expect(run_ruby(code)[1]).to eq ''
    end

    it "keeps counting with this gem's routines" do
      expect(run_ruby(code)[0]).to eq "16\n"
    end
  end
end
