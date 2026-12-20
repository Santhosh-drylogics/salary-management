require "rails_helper"

RSpec.describe StatutoryRuleSets do
  describe ".diff" do
    it "returns nothing for equal values" do
      expect(described_class.diff({ "a" => { "b" => 1 } }, { "a" => { "b" => 1 } })).to eq([])
      expect(described_class.diff(1, 1)).to eq([])
    end

    it "lists changed, added and removed leaves with their JSON paths" do
      before = { "pf" => { "rate" => 12, "cap" => 15_000 }, "old" => true }
      after = { "pf" => { "rate" => 10, "cap" => 15_000 }, "new" => "x" }
      expect(described_class.diff(before, after)).to contain_exactly(
        { path: "/pf/rate", from: 12, to: 10 }, { path: "/old", from: true, to: nil }, { path: "/new", from: nil, to: "x" }
      )
    end

    it "reports a whole subtree when a hash replaces a scalar" do
      expect(described_class.diff({ "a" => 1 }, { "a" => { "b" => 2 } })).to eq([ { path: "/a", from: 1, to: { "b" => 2 } } ])
      expect(described_class.diff({ "a" => [ 1 ] }, { "a" => 3 })).to eq([ { path: "/a", from: [ 1 ], to: 3 } ])
    end

    it "uses / as the path of a changed root value" do
      expect(described_class.diff(1, 2)).to eq([ { path: "/", from: 1, to: 2 } ])
      expect(described_class.diff({}, nil)).to eq([ { path: "/", from: {}, to: nil } ])
    end
  end
end
