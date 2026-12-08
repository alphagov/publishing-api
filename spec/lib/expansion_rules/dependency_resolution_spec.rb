RSpec.describe ExpansionRules::DependencyResolution do
  describe "#valid_link_types_path?" do
    subject do
      described_class.new(ExpansionRules).valid_link_types_path?(link_types_path)
    end

    context "when the path is a shared navigation's items, walked from an item to the navigation and back out" do
      let(:link_types_path) { %i[navigation_items shared_navigations] }
      it { is_expected.to be true }
    end
  end
end
