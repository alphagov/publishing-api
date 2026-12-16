RSpec.describe LinkExpansion::LinkReference do
  describe "#valid_link_node?" do
    let(:node) { double(:node, link_types_path:) }
    subject { described_class.new.valid_link_node?(node) }

    context "a single item in link_types_path" do
      let(:link_types_path) { [:anything] }
      it { is_expected.to be true }
    end

    context "a valid multi item link_types_path" do
      let(:link_types_path) { %i[child_taxons child_taxons] }
      it { is_expected.to be true }
    end

    context "an invalid multi item link_types_path" do
      let(:link_types_path) { %i[child_taxons parent] }
      it { is_expected.to be false }
    end
  end

  describe "#child_links_by_link_type" do
    include DependencyResolutionHelper

    let(:content_id) { SecureRandom.uuid }
    let(:edition_target) { SecureRandom.uuid }
    let(:link_set_target) { SecureRandom.uuid }
    let(:with_drafts) { false }

    subject(:links) do
      described_class.new.child_links_by_link_type(
        content_id:,
        link_types_path: [:parent_taxons],
        locale: "en",
        with_drafts:,
      )
    end

    def content_ids(link_type)
      links[link_type].map { |link| link[:content_id] }
    end

    before do
      create_edition(edition_target, "/edition-target")
      create_edition(link_set_target, "/link-set-target")
      create_edition(content_id, "/content", links_hash: { parent_taxons: [edition_target] })
    end

    it "returns the edition links of the content" do
      expect(content_ids(:parent_taxons)).to eq [edition_target]
    end

    context "when an edition link's target is already on the path from the root" do
      subject(:links) do
        described_class.new.child_links_by_link_type(
          content_id:,
          link_types_path: [:parent_taxons],
          locale: "en",
          with_drafts:,
          parent_content_ids: [edition_target],
        )
      end

      it "doesn't return it, so that cycles are cut" do
        expect(links[:parent_taxons]).to be_blank
      end
    end

    context "when the content has a link set link of the same link type" do
      before { create_link(content_id, link_set_target, :parent_taxons) }

      it "prefers the edition links, as root_links_by_link_type does" do
        expect(content_ids(:parent_taxons)).to eq [edition_target]
      end
    end

    context "when the content has a link set link of a different link type" do
      before { create_link(content_id, link_set_target, :root_taxon) }

      it "returns both" do
        expect(content_ids(:parent_taxons)).to eq [edition_target]
        expect(content_ids(:root_taxon)).to eq [link_set_target]
      end
    end

    context "when the content has a newer draft edition" do
      before do
        create_edition(content_id, "/content", factory: :draft_edition, version: 2, links_hash: { parent_taxons: [link_set_target] })
      end

      it "uses the live edition's links when not including drafts" do
        expect(content_ids(:parent_taxons)).to eq [edition_target]
      end

      context "and drafts are included" do
        let(:with_drafts) { true }

        it "uses the draft edition's links" do
          expect(content_ids(:parent_taxons)).to eq [link_set_target]
        end
      end
    end
  end
end
