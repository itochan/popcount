# frozen_string_literal: true

RSpec.describe PopCount do
  it 'counts like String#popcount' do
    expect(described_class.new('Ruby').count).to eq 16
  end

  it 'counts like String#popcount_cpu' do
    expect(described_class.new('Ruby').count_cpu).to eq 16
  end

  it 'accepts objects that convert to String' do
    expect(described_class.new(instance_double(String, to_str: 'Ruby')).count).to eq 16
  end

  it 'raises TypeError for non-String arguments' do
    expect { described_class.new(123) }.to raise_error(TypeError)
  end

  describe 'deprecation warning' do
    let(:code) { 'require "popcount"; 2.times { PopCount.new("Ruby").count }' }
    let(:warning) { "-e:1: warning: PopCount is deprecated; use String#popcount instead\n" }

    it 'is hidden by default' do
      expect(run_ruby(code)[1]).to eq ''
    end

    it 'is shown once, pointing at the caller, with -W:deprecated' do
      expect(run_ruby(code, '-W:deprecated')[1].lines).to eq [warning]
    end
  end
end
