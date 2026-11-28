RSpec.describe PopCount do
  it "string popcount" do
    pc = PopCount.new("Ruby")
    expect(pc.count).to eq 16
  end
end
