class RemovePreRenderedGovspeakFromEditions < ActiveRecord::Migration[8.1]
  class Edition < ApplicationRecord
    self.table_name = "editions"
  end

  class Cleaner
    RENDERED_BY = "rendered_by".freeze
    PUBLISHING_API = "publishing-api".freeze

    def self.call(value)
      case value
      when Array
        value
          .reject { |i| rendered_by_publishing_api?(i) }
          .map { |i| call(i) }
      when Hash
        value.transform_values { |i| call(i) }
      else
        value
      end
    end

    def self.rendered_by_publishing_api?(element)
      element.is_a?(Hash) && (element[RENDERED_BY] || element[RENDERED_BY.to_sym]) == PUBLISHING_API
    end
  end

  BATCH_SIZE = 250

  disable_ddl_transaction!

  def up
    updated = 0

    Edition.where("details::text LIKE ?", "%\"#{Cleaner::RENDERED_BY}\"%").in_batches(of: BATCH_SIZE) do |batch|
      rows = batch.pluck(:id, :details)
      changed = rows.filter_map do |id, details|
        cleaned = Cleaner.call(details)
        [id, cleaned] if cleaned != details
      end

      update_details(changed)

      updated += changed.size
      say "Checked up to edition ${rows.map(&:first).max} (changed #{changed.size} of #{rows.size} in this batch, #{updated} overall)"
    end

    say "Removed pre-rendered Govspeak from #{updated} editions"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

private

  def update_details(rows)
    return if rows.empty?

    values = rows.map { |id, details| "(#{connection.quote(id)}, #{connection.quote(details.to_json)}::jsonb)" }.join(", ")

    connection.exec_update(<<~SQL, "Update editions.details")
      UPDATE editions AS e
      SET details = v.details
      FROM (VALUES #{values}) AS v(id, details)
      WHERE e.id = v.id
    SQL
  end
end
