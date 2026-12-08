RSpec.describe "shared navigation content" do
  let(:content_id) { SecureRandom.uuid }
  # The first item is the page that owns the navigation, so it isn't listed in `ordered_navigation_items`.
  let(:item_ids) { [SecureRandom.uuid, SecureRandom.uuid] }
  let(:payload) do
    {
      bulk_publishing: false,
      content_id:,
      title: "Pathways to Growth navigation",
      publishing_app: "whitehall",
      document_type: "shared_navigation",
      schema_name: "shared_navigation",
      locale: "en",
      details: { ordered_navigation_items: item_ids.drop(1).map { |id| { content_id: id } } },
      links: { navigation_items: item_ids },
    }
  end

  it "can be saved as a draft with no base_path and no rendering_app" do
    expect { Commands::V2::PutContent.call(payload) }.to change(Edition, :count).by(1)

    edition = Document.find_by(content_id:).draft
    expect(edition.base_path).to be_nil
    expect(edition.rendering_app).to be_nil
  end

  it "saves the navigation items as edition links" do
    Commands::V2::PutContent.call(payload)

    edition = Document.find_by(content_id:).draft
    expect(edition.links.map { |link| [link.link_type, link.target_content_id] })
      .to match_array(item_ids.map { |id| ["navigation_items", id] })
  end

  it "can be published" do
    Commands::V2::PutContent.call(payload)

    expect { Commands::V2::Publish.call({ content_id:, update_type: "major" }) }.not_to raise_error
    expect(Document.find_by(content_id:).live.state).to eq("published")
  end
end
