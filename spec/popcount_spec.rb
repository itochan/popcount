# frozen_string_literal: true

RSpec.describe PopCount do
  it "string popcount" do
    pc = described_class.new("Ruby")
    expect(pc.count).to eq 16
  end
end
