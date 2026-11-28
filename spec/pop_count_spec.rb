# frozen_string_literal: true

require 'rbconfig'

RSpec.describe PopCount do
  x86 = RbConfig::CONFIG['host_cpu'].match?(/\A(x86_64|x64|amd64|i[3-6]86)\z/)
  popcnt_disabled = !ENV.fetch('POPCOUNT_DISABLE_POPCNT', '').empty?

  describe '::CPU_IMPLEMENTATION' do
    it 'is a frozen diagnostic name' do
      expect(described_class::CPU_IMPLEMENTATION).to be_a(String).and be_frozen
    end

    # CI runs the whole suite twice on x86_64: with POPCNT and with it disabled.
    it 'is "popcnt" on x86 CI runners', if: x86 && ENV.key?('CI') && !popcnt_disabled do
      expect(described_class::CPU_IMPLEMENTATION).to eq 'popcnt'
    end

    it 'is the plain builtin when POPCOUNT_DISABLE_POPCNT is set', if: popcnt_disabled do
      expect(described_class::CPU_IMPLEMENTATION).to eq 'builtin'
    end
  end
end
