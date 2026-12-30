defmodule Refood.Repo.Migrations.AddQuantityToStorageItems do
  @moduledoc """
  Turns `storage_items` from one row per physical unit into one row per product
  and storage, holding a quantity.

  Existing rows are merged: the quantity is how many there were and the expiry
  date is the earliest one.
  """
  use Ecto.Migration

  def up do
    alter table(:storage_items) do
      add :quantity, :integer, null: false, default: 0
    end

    flush()

    execute """
    UPDATE storage_items i
    SET quantity = g.quantity, expires_at = g.expires_at
    FROM (
      SELECT (array_agg(id ORDER BY id))[1] AS id, count(*) AS quantity, min(expires_at) AS expires_at
      FROM storage_items
      GROUP BY storage_id, product_id
    ) g
    WHERE g.id = i.id
    """

    # Every merged group kept its count on one row; the others are still 0.
    execute "DELETE FROM storage_items WHERE quantity = 0"

    create unique_index(:storage_items, [:storage_id, :product_id])
    create constraint(:storage_items, :quantity_must_not_be_negative, check: "quantity >= 0")
  end

  def down do
    drop constraint(:storage_items, :quantity_must_not_be_negative)
    drop unique_index(:storage_items, [:storage_id, :product_id])

    alter table(:storage_items) do
      remove :quantity
    end
  end
end
