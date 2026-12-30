defmodule Refood.Inventory.Item do
  @moduledoc """
  How many of a product a storage holds. No row means none.
  """
  use Refood.Schema

  alias Refood.Inventory.Product
  alias Refood.Inventory.Storage

  @max_quantity 999_999

  schema "storage_items" do
    field :quantity, :integer, default: 0
    field :expires_at, :date

    belongs_to :product, Product
    belongs_to :storage, Storage

    timestamps format: :utc_datetime
  end

  def max_quantity, do: @max_quantity

  def quantity_changeset(struct, attrs) do
    struct
    |> cast(attrs, [:quantity], message: fn _field, _meta -> "use um número inteiro" end)
    |> validate_required([:quantity, :product_id, :storage_id])
    |> validate_number(:quantity,
      greater_than_or_equal_to: 0,
      message: "deve ser igual ou maior que 0"
    )
    |> validate_number(:quantity,
      less_than_or_equal_to: @max_quantity,
      message: "não pode passar de #{@max_quantity}"
    )
    |> foreign_key_constraint(:product_id)
    |> foreign_key_constraint(:storage_id)
  end
end
