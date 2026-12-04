require Dir[Rails.root.join("db/migrate/*_remove_pre_rendered_govspeak_from_editions.rb")].sole

RSpec.describe RemovePreRenderedGovspeakFromEditions do
  subject(:run) { described_class.new.up }

  let(:govspeak) { { content_type: "text/govspeak", content: "## hi" } }
  let(:cached_html) { { content_type: "text/html", content: "<h2>hi</h2>\n", rendered_by: "publishing-api", govspeak_version: "10.8.0" } }
  let(:app_html) { { content_type: "text/html", content: "<p>own</p>", rendered_by: "whitehall" } }

  around do |example|
    verbosity = ActiveRecord::Migration.verbose
    ActiveRecord::Migration.verbose = false
    example.run
    ActiveRecord::Migration.verbose = verbosity
  end

  def capture_updates(&block)
    statements = []
    collector = ->(*, payload) { statements << payload[:sql] if payload[:name] == "Update editions.details" }
    ActiveSupport::Notifications.subscribed(collector, "sql.active_record", &block)
    statements
  end

  describe "#up" do
    it "removes the HTML Publishing API cached and keeps the Govspeak" do
      edition = create(:edition, details: { body: [govspeak, cached_html] })

      run

      expect(edition.reload.details).to eq(body: [govspeak])
    end

    it "leaves HTML the publishing application sent itself alone" do
      edition = create(:edition, details: { body: [govspeak, app_html] })

      run

      expect(edition.reload.details).to eq(body: [govspeak, app_html])
    end

    it "cleans nested content arrays and leaves everything ese in the hash alone" do
      edition = create(:edition, details: {
        parts: [{ title: "Part 1", body: [govspeak, cached_html] }],
        body: [govspeak],
        maximum_pages_embedded: 10,
      })

      run

      expect(edition.reload.details).to eq(
        parts: [{ title: "Part 1", body: [govspeak] }],
        body: [govspeak],
        maximum_pages_embedded: 10,
      )
    end

    it "does not write to editions that have nothing cached" do
      create(:edition, details: { body: [govspeak] })

      updates = capture_updates { run }

      expect(updates).to be_empty
    end

    it "writes each batch with a single UPDATE statement" do
      editions = create_list(:edition, 3, details: { body: [govspeak, cached_html] })

      updates = capture_updates { run }

      expect(updates.size).to eq(1)
      expect(editions.map { |edition| edition.reload.details }).to all(eq(body: [govspeak]))
    end

    it "processes more than one batch" do
      count = RemovePreRenderedGovspeakFromEditions::BATCH_SIZE + 1
      Document.insert_all!(Array.new(count) { { content_id: SecureRandom.uuid, locale: "en" } })
      Edition.insert_all!(Document.order(:id).last(count).pluck(:id).each_with_index.map do |document_id, i|
        { document_id:,
          base_path: "/pp8040-#{i}",
          state: "draft",
          content_store: "draft",
          schema_name: "generic",
          document_type: "services_and_information",
          title: "bulk",
          publishing_app: "publisher",
          rendering_app: "frontend",
          details: { body: [govspeak, cached_html] } }
      end)

      updates = capture_updates { run }

      expect(updates.size).to eq(2)
      expect(Edition.where("base_path LIKE '/pp8040-%'").where("details::text LIKE ?", "%rendered_by%")).not_to exist
    end

    it "does not bump update_at" do
      edition = create(:edition, details: { body: [govspeak, cached_html] })

      expect { run }.not_to(change { edition.reload.updated_at })
    end

    it "perserves content that needs careful SQL quoting" do
      awkward = { content_type: "text/govspeak", content: "It's \"quoted\"\nwith \\ backslashes, a\ttab, unicode ’ →🇬🇧, ::jsonb -- ; %{braces} and ? placeholders" }
      edition = create(:edition, details: { body: [awkward, cached_html] })

      run

      expect(edition.reload.details).to eq(body: [awkward])
    end
  end

  describe "#down" do
    it "is irreversible" do
      expect { described_class.new.down }.to raise_error(ActiveRecord::IrreversibleMigration)
    end
  end
end
