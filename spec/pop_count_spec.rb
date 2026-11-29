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
end
