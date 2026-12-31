RSpec.describe "Edition Links" do
  include DependencyResolutionHelper

  let(:locale) { "en" }
  let(:with_drafts) { false }
  let(:source_content_id) { SecureRandom.uuid }

  subject(:expanded_links) do
    LinkExpansion.by_content_id(
      source_content_id,
      locale:,
      with_drafts:,
    ).links_with_content
  end

  context "when there are no edition links" do
    it "performs no expansion" do
      expect(expanded_links).to be_empty
    end
  end

  shared_examples "has link" do |base_path: "/target", link_type: :test|
    it "has links of type #{link_type}" do
      expect(expanded_links).to include(link_type)
    end

    it "has a link to target of type #{link_type}" do
      expect(expanded_links[link_type]).to match_array([
        a_hash_including(base_path:),
      ])
    end
  end

  shared_examples "doesn't have link" do
    it "has no links of type test" do
      expect(expanded_links).to_not include(:test)
    end
  end

  context "with a single direct edition link" do
    let(:source_factory) { :live_edition }
    let(:target_factory) { :live_edition }
    let(:source_locale) { :en }
    let(:target_locale) { :en }
    let(:target_content_id) { SecureRandom.uuid }

    before do
      create_edition(
        source_content_id,
        "/source",
        factory: source_factory,
        locale: source_locale,
        links_hash: { test: [target_content_id] },
      )

      create_edition(
        target_content_id,
        "/target",
        locale: target_locale,
        factory: target_factory,
      )
    end

    context "when target is published" do
      include_examples "has link"
    end

    context "when target is published and source is draft" do
      let(:source_factory) { :draft_edition }
      include_examples "doesn't have link"
    end

    context "when target is published and source is draft but we include drafts" do
      let(:source_factory) { :draft_edition }
      let(:with_drafts) { true }
      include_examples "has link"
    end

    context "when target is draft" do
      let(:target_factory) { :draft_edition }
      include_examples "doesn't have link"
    end

    context "when target is draft and source is draft" do
      let(:target_factory) { :draft_edition }
      let(:source_factory) { :draft_edition }
      include_examples "doesn't have link"
    end

    context "when target is draft and source is draft but we include drafts" do
      let(:target_factory) { :draft_edition }
      let(:source_factory) { :draft_edition }
      let(:with_drafts) { true }
      include_examples "has link"
    end

    context "with a draft and published target" do
      before do
        create_edition(
          target_content_id,
          "/target.draft",
          factory: :draft_edition,
          version: 2,
        )
      end

      include_examples "has link"

      context "but we include drafts" do
        let(:with_drafts) { true }
        include_examples "has link", base_path: "/target.draft"
      end
    end

    context "with a superseded target" do
      let(:target_factory) { :superseded_edition }
      include_examples "doesn't have link"
    end

    context "with an english source and french target" do
      let(:target_locale) { :fr }
      include_examples "doesn't have link"
    end

    context "with an french source and french target" do
      let(:source_locale) { :fr }
      let(:target_locale) { :fr }
      let(:locale) { :fr }
      include_examples "has link"
    end
  end

  context "with a single edition link that is of a reverse link type" do
    let(:parent_content_id) { SecureRandom.uuid }
    let(:child_content_id) { SecureRandom.uuid }

    before do
      create_edition(
        child_content_id,
        "/child",
        links_hash: { parent: [parent_content_id] },
      )

      create_edition(parent_content_id, "/parent")
    end

    context "when the parent is the source" do
      let(:source_content_id) { parent_content_id }
      include_examples "has link", link_type: :children, base_path: "/child"

      it "should include the parent in the link" do
        expect(expanded_links[:children][0][:links]).to include(:parent)
        expect(expanded_links[:children][0][:links][:parent]).to match_array([
          a_hash_including(base_path: "/parent"),
        ])
      end
    end

    context "when the child is the source" do
      let(:source_content_id) { child_content_id }
      include_examples "has link", link_type: :parent, base_path: "/parent"
    end
  end

  context "with navigation_items edition links from a shared_navigation" do
    let(:navigation_content_id) { SecureRandom.uuid }
    let(:landing_page_content_id) { SecureRandom.uuid }
    let(:child_page_content_id) { SecureRandom.uuid }
    let(:ordered_navigation_items) { [{ content_id: child_page_content_id }] }
    let(:navigation_items) { [landing_page_content_id, child_page_content_id] }

    before do
      create_edition(landing_page_content_id, "/landing-page")
      create_edition(child_page_content_id, "/landing-page/child-page")

      create_edition(
        navigation_content_id,
        nil,
        document_type: "shared_navigation",
        schema_name: "shared_navigation",
        rendering_app: nil,
        details: { ordered_navigation_items: },
        links_hash: { navigation_items: },
      )
    end

    context "when a page in the navigation is the source" do
      let(:source_content_id) { child_page_content_id }

      it "has the navigation as a shared_navigations link, with its ordered_navigation_items" do
        expect(expanded_links[:shared_navigations]).to match([
          a_hash_including(
            content_id: navigation_content_id,
            details: { ordered_navigation_items: },
          ),
        ])
      end

      it "expands every page in the navigation under the shared_navigations link, in link order" do
        expect(expanded_links.dig(:shared_navigations, 0, :links, :navigation_items)).to match([
          a_hash_including(content_id: landing_page_content_id, base_path: "/landing-page", links: {}),
          a_hash_including(content_id: child_page_content_id, base_path: "/landing-page/child-page", links: {}),
        ])
      end

      context "and the navigation has a draft that adds a page" do
        let(:new_page_content_id) { SecureRandom.uuid }

        before do
          create_edition(new_page_content_id, "/landing-page/new-page")
          create_edition(
            navigation_content_id,
            nil,
            factory: :draft_edition,
            version: 2,
            document_type: "shared_navigation",
            schema_name: "shared_navigation",
            rendering_app: nil,
            links_hash: { navigation_items: navigation_items + [new_page_content_id] },
          )
        end

        it "doesn't include the new page when not including drafts" do
          expect(expanded_links.dig(:shared_navigations, 0, :links, :navigation_items).map { _1[:content_id] })
            .to eq([landing_page_content_id, child_page_content_id])
        end

        context "and drafts are included" do
          let(:with_drafts) { true }

          it "includes the new page" do
            expect(expanded_links.dig(:shared_navigations, 0, :links, :navigation_items).map { _1[:content_id] })
              .to eq([landing_page_content_id, child_page_content_id, new_page_content_id])
          end
        end
      end

      context "and a page in the navigation has been withdrawn" do
        let(:withdrawn_page_content_id) { SecureRandom.uuid }
        let(:navigation_items) { [landing_page_content_id, withdrawn_page_content_id, child_page_content_id] }

        before { create_edition(withdrawn_page_content_id, "/landing-page/gone", factory: :withdrawn_unpublished_edition) }

        it "leaves that page out of the expanded navigation" do
          expect(expanded_links.dig(:shared_navigations, 0, :links, :navigation_items).map { _1[:content_id] })
            .to eq([landing_page_content_id, child_page_content_id])
        end
      end
    end

    context "when the page that owns the navigation is the source" do
      let(:source_content_id) { landing_page_content_id }

      it "has the navigation as a shared_navigations link" do
        expect(expanded_links[:shared_navigations]).to match([
          a_hash_including(content_id: navigation_content_id),
        ])
      end
    end
  end

  context "with an edition link that is of a recursive link type" do
    let(:child_content_id) { SecureRandom.uuid }
    let(:parent_content_id) { SecureRandom.uuid }
    let(:grandparent_content_id) { SecureRandom.uuid }
    let(:source_content_id) { child_content_id }

    before do
      create_edition(
        child_content_id,
        "/child",
        links_hash: { parent: [parent_content_id] },
      )

      create_edition(parent_content_id, "/parent")
      create_edition(grandparent_content_id, "/grandparent")
      create_link(parent_content_id, grandparent_content_id, :parent)
    end

    include_examples "has link", link_type: :parent, base_path: "/parent"

    it "expands the link set links of the edition link target" do
      expect(expanded_links[:parent][0][:links][:parent]).to match_array([
        a_hash_including(base_path: "/grandparent"),
      ])
    end
  end

  context "with both edition links and link set links " do
    let(:edition_target_content_id) { SecureRandom.uuid }
    let(:linkset_target_content_id) { SecureRandom.uuid }
    let(:edition_link_type) { :test }
    let(:linkset_link_type) { :test }
    let(:edition_target_factory) { :live_edition }

    before do
      create_edition(
        source_content_id,
        "/source",
        links_hash: { edition_link_type => [edition_target_content_id] },
      )

      create_edition(edition_target_content_id, "/target", factory: edition_target_factory)
      create_edition(linkset_target_content_id, "/other-target")

      create_link(source_content_id, linkset_target_content_id, linkset_link_type)
    end

    context "and they are of the same link type" do
      it "has only the edition link as edition links take precedence" do
        expect(expanded_links[:test]).to match_array([
          a_hash_including(base_path: "/target"),
        ])
      end

      context "but the edition link target is unpublished" do
        let(:edition_target_factory) { :unpublished_edition }

        it "has neither link as the edition link still takes precedence" do
          expect(expanded_links).to_not include(:test)
        end
      end
    end

    context "and they are different link types" do
      let(:linkset_link_type) { :test2 }

      it "has both the edition link and linkset link" do
        expect(expanded_links[:test]).to match_array([
          a_hash_including(base_path: "/target"),
        ])

        expect(expanded_links[:test2]).to match_array([
          a_hash_including(base_path: "/other-target"),
        ])
      end
    end
  end

  context "with both edition links and link set links of a reverse link type" do
    let(:edition_child_content_id) { SecureRandom.uuid }
    let(:linkset_child_content_id) { SecureRandom.uuid }
    let(:edition_child_factory) { :live_edition }

    before do
      create_edition(source_content_id, "/parent")

      create_edition(
        edition_child_content_id,
        "/edition-child",
        factory: edition_child_factory,
        links_hash: { parent: [source_content_id] },
      )

      create_edition(linkset_child_content_id, "/linkset-child")
      create_link(linkset_child_content_id, source_content_id, :parent)
    end

    it "has only the edition link as edition links take precedence" do
      expect(expanded_links[:children]).to match_array([
        a_hash_including(base_path: "/edition-child"),
      ])
    end

    context "but the edition-linking child is unpublished" do
      let(:edition_child_factory) { :unpublished_edition }

      it "has neither link as the edition link still takes precedence" do
        expect(expanded_links).to_not include(:children)
      end
    end
  end

  context "with nested edition links" do
    let(:with_drafts) { false }
    let(:ids) { Array.new(4) { SecureRandom.uuid } }
    let(:a) { ids[0] }
    let(:b) { ids[1] }
    let(:c) { ids[2] }
    let(:d) { ids[3] }
    let(:source_content_id) { a }

    context "when the link type is recursive" do
      before do
        create_edition(a, "/a", links_hash: { parent: [b] })
        create_edition(b, "/b", links_hash: { parent: [c] })
        create_edition(c, "/c", links_hash: { parent: [d] })
        create_edition(d, "/d")
      end

      it "expands every level of the edition links" do
        expect(expanded_links[:parent]).to match_array([a_hash_including(base_path: "/b")])
        expect(expanded_links.dig(:parent, 0, :links, :parent)).to match_array([a_hash_including(base_path: "/c")])
        expect(expanded_links.dig(:parent, 0, :links, :parent, 0, :links, :parent)).to match_array([a_hash_including(base_path: "/d")])
      end

      context "and an intermediate edition has a newer draft" do
        before do
          create_edition(b, "/b", factory: :draft_edition, links_hash: { parent: [d] }, version: 2)
        end

        it "follows the live edition's links when not including drafts" do
          expect(expanded_links.dig(:parent, 0, :links, :parent)).to match_array([a_hash_including(base_path: "/c")])
        end

        context "and drafts are included" do
          let(:with_drafts) { true }

          it "follows the draft edition's links" do
            expect(expanded_links.dig(:parent, 0, :links, :parent)).to match_array([a_hash_including(base_path: "/d")])
          end
        end
      end
    end

    context "when the links form a cycle" do
      before do
        create_edition(a, "/a", links_hash: { parent_taxons: [b] })
        create_edition(b, "/b", links_hash: { parent_taxons: [a] })
      end

      it "stops expanding" do
        expect(expanded_links.dig(:parent_taxons, 0, :links, :parent_taxons, 0, :links)).to be_empty
      end
    end

    context "when the links follow a valid multi-level path" do
      before do
        create_edition(a, "/a", links_hash: { ordered_related_items: [b] })
        create_edition(b, "/b", links_hash: { mainstream_browse_pages: [c] })
        create_edition(c, "/c", links_hash: { parent: [d] })
        create_edition(d, "/d")
      end

      it "expands the whole path" do
        expect(expanded_links.dig(:ordered_related_items, 0, :links, :mainstream_browse_pages, 0, :links, :parent)).to match_array([
          a_hash_including(base_path: "/d"),
        ])
      end
    end

    context "when the links do not follow a valid multi-level path" do
      before do
        create_edition(a, "/a", links_hash: { mainstream_browse_pages: [b] })
        create_edition(b, "/b", links_hash: { ordered_related_items: [c] })
        create_edition(c, "/c")
      end

      it "doesn't expand beyond the first level" do
        expect(expanded_links[:mainstream_browse_pages]).to match_array([a_hash_including(base_path: "/b")])
        expect(expanded_links.dig(:mainstream_browse_pages, 0, :links)).to be_empty
      end
    end

    context "when the nested links are reverse edition links" do
      let(:source_content_id) { a }

      before do
        create_edition(a, "/a")
        create_edition(b, "/b", links_hash: { parent_taxons: [a] })
        create_edition(c, "/c", links_hash: { parent_taxons: [b] })
      end

      it "expands the reverse links recursively" do
        expect(expanded_links[:child_taxons]).to match_array([a_hash_including(base_path: "/b")])
        expect(expanded_links.dig(:child_taxons, 0, :links, :child_taxons)).to match_array([a_hash_including(base_path: "/c")])
      end
    end
  end
end
