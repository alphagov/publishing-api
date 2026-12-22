RSpec.describe DependencyResolution::LinkReference do
  describe "#valid_link_node?" do
    let(:node) { double(:node, link_types_path:, links: node_links) }
    let(:node_links) { [] }
    subject { described_class.new.valid_link_node?(node) }

    context "a single item in link_types_path" do
      let(:link_types_path) { [:anything] }
      it { is_expected.to be true }
    end

    context "child links are present on the node" do
      let(:link_types_path) { %i[anything anything] }
      let(:node_links) { [SecureRandom.uuid, SecureRandom.uuid] }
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
    let(:edition_dependent) { SecureRandom.uuid }
    let(:link_set_dependent) { SecureRandom.uuid }
    let(:with_drafts) { false }

    subject(:links) do
      described_class.new.child_links_by_link_type(
        content_id:,
        link_types_path: [:parent],
        locale: "en",
        with_drafts:,
      )
    end

    def content_ids(link_type)
      links[link_type].map { |link| link[:content_id] }
    end

    before do
      create_edition(edition_dependent, "/edition-dependent", links_hash: { mainstream_browse_pages: [content_id] })
    end

    it "returns the editions that link to the content" do
      expect(content_ids(:mainstream_browse_pages)).to eq [edition_dependent]
    end

    context "when an edition that links to the content is already on the path from the root" do
      subject(:links) do
        described_class.new.child_links_by_link_type(
          content_id:,
          link_types_path: [:parent],
          locale: "en",
          with_drafts:,
          parent_content_ids: [edition_dependent],
        )
      end

      it "doesn't return it, so that cycles are cut" do
        expect(links[:mainstream_browse_pages]).to be_blank
      end
    end

    context "when a link set also links to the content with the same link type" do
      before { create_link(link_set_dependent, content_id, :mainstream_browse_pages) }

      it "returns both, as root_links_by_link_type does" do
        expect(content_ids(:mainstream_browse_pages)).to match_array([edition_dependent, link_set_dependent])
      end
    end

    context "when a document links to the content both in its link set and in its edition" do
      before { create_link(edition_dependent, content_id, :mainstream_browse_pages) }

      # The link set copy has has_own_links / is_linked_to flags that may stop us looking for children, which the
      # edition copy doesn't have
      it "returns the edition copy, once" do
        expect(links[:mainstream_browse_pages]).to match([a_hash_including(content_id: edition_dependent, edition_id: be_present)])
      end
    end

    context "when the edition is a draft" do
      let(:draft_dependent) { SecureRandom.uuid }

      before do
        create_edition(draft_dependent, "/draft-dependent", factory: :draft_edition, links_hash: { mainstream_browse_pages: [content_id] })
      end

      it "doesn't return it when not including drafts" do
        expect(content_ids(:mainstream_browse_pages)).to eq [edition_dependent]
      end

      context "and drafts are included" do
        let(:with_drafts) { true }

        it "returns it" do
          expect(content_ids(:mainstream_browse_pages)).to match_array([edition_dependent, draft_dependent])
        end
      end
    end
  end
end
