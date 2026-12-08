RSpec.describe "shared navigation link expansion" do
  include DependencyResolutionHelper

  let(:navigation_id) { SecureRandom.uuid }
  let(:landing_id) { SecureRandom.uuid }
  let(:child_id) { SecureRandom.uuid }
  let(:other_child_id) { SecureRandom.uuid }
  # The first item is the page that owns the navigation (the landing page), so it isn't in the ordered list.
  let(:item_ids) { [landing_id, child_id, other_child_id] }
  let(:child_ids) { [child_id, other_child_id] }

  let(:large_details) { { body: "x" * 20_000, nested: { more: "y" * 5_000 } } }

  before do
    create_edition(
      navigation_id,
      nil,
      document_type: "shared_navigation",
      schema_name: "shared_navigation",
      title: "Pathways to Growth navigation",
      details: { ordered_navigation_items: child_ids.map { |id| { content_id: id } } },
      links_hash: { navigation_items: item_ids },
    )
    create_edition(landing_id, "/pathways", title: "Pathways to Growth", document_type: "mini_site_landing", schema_name: "mini_site", details: large_details)
    create_edition(child_id, "/pathways/skills", title: "Develop skills", document_type: "mini_site_child", schema_name: "mini_site", details: large_details)
    create_edition(other_child_id, "/pathways/finance", title: "Access finance", document_type: "mini_site_child", schema_name: "mini_site", details: large_details)
  end

  describe "expanding the links of a page in the navigation" do
    subject(:navigation) do
      LinkExpansion.by_content_id(page_id, locale: "en", with_drafts:).links_with_content.fetch(:shared_navigations).first
    end

    let(:page_id) { child_id }
    let(:with_drafts) { false }
    let(:items) { navigation.fetch(:links).fetch(:navigation_items) }

    it "has one shared navigation" do
      expanded = LinkExpansion.by_content_id(page_id, locale: "en", with_drafts:).links_with_content
      expect(expanded.fetch(:shared_navigations).size).to eq(1)
    end

    it "includes every page in the navigation, not only the current one" do
      expect(items.map { |item| item[:title] }).to match_array(["Pathways to Growth", "Develop skills", "Access finance"])
    end

    it "lists the pages in link order, starting with the page that owns the navigation" do
      expect(items.map { |item| item[:title] }).to eq(["Pathways to Growth", "Develop skills", "Access finance"])
    end

    context "when the page is the one that owns the navigation" do
      let(:page_id) { landing_id }

      it "also has the navigation, with every page in it" do
        expect(navigation[:content_id]).to eq(navigation_id)
        expect(items.map { |item| item[:content_id] }).to eq(item_ids)
      end
    end

    it "gives each navigation item its title, locale and base_path" do
      expect(items).to all(include(:content_id, :title, :locale, :base_path))
    end

    it "expands the navigation itself to just its identifying fields and the order of its items" do
      expect(navigation.except(:links)).to eq(
        content_id: navigation_id,
        title: "Pathways to Growth navigation",
        locale: "en",
        details: { ordered_navigation_items: child_ids.map { |id| { content_id: id } } },
      )
    end

    it "doesn't include the details or the own links of the navigation items" do
      expect(items).to all(satisfy { |item| !item.key?(:details) && item[:links] == {} })
    end

    it "expands the navigation and its items with the same fields as the committed Mini Site example" do
      example = JSON.parse(Rails.root.join("content_schemas/examples/mini_site/frontend/mini-site-child.json").read)
      example_navigation = example.dig("links", "shared_navigations", 0)

      expect(navigation.keys.map(&:to_s)).to match_array(example_navigation.keys)
      expect(items.first.keys.map(&:to_s)).to match_array(example_navigation.dig("links", "navigation_items", 0).keys)
    end

    context "when there is a draft of the navigation with an extra page" do
      let(:extra_child_id) { SecureRandom.uuid }

      before do
        create_edition(extra_child_id, "/pathways/extra", title: "Extra page", document_type: "mini_site_child", schema_name: "mini_site")
        create_edition(
          navigation_id,
          nil,
          factory: :draft_edition,
          version: 2,
          document_type: "shared_navigation",
          schema_name: "shared_navigation",
          title: "Pathways to Growth navigation",
          details: { ordered_navigation_items: (child_ids + [extra_child_id]).map { |id| { content_id: id } } },
          links_hash: { navigation_items: item_ids + [extra_child_id] },
        )
      end

      it "only includes the pages of the live navigation when not including drafts" do
        expect(items.map { |item| item[:title] }).not_to include("Extra page")
      end

      context "and drafts are included" do
        let(:with_drafts) { true }

        it "includes the pages of the draft navigation" do
          expect(items.map { |item| item[:title] }).to include("Extra page")
        end
      end
    end
  end

  describe "dependency resolution" do
    def dependencies_of(content_id)
      Queries::ContentDependencies.new(content_id:, locale: "en", content_stores: %w[live]).call
    end

    it "re-presents the navigation and every other page in it when a page changes" do
      expect(dependencies_of(child_id)).to match_array(
        [[navigation_id, "en"], [landing_id, "en"], [other_child_id, "en"]],
      )
    end

    it "re-presents every page in the navigation when the navigation changes" do
      expect(dependencies_of(navigation_id)).to match_array(
        [[landing_id, "en"], [child_id, "en"], [other_child_id, "en"]],
      )
    end
  end
end
