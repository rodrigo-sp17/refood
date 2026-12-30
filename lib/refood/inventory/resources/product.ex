defmodule Refood.Inventory.Product do
  @moduledoc """
  A catalog entry, shared by every storage. Described by name, packaging and
  weight, e.g. "ARROZ SACO 1KG".
  """
  use Refood.Schema

  alias Refood.Inventory.Item

  # A number and a unit, e.g. 1KG, 500ML, 1,5L or 6X200ML.
  @weight_format ~r/^\d+([.,]\d+)?(x\d+([.,]\d+)?)?\p{L}+$/iu

  schema "products" do
    field :name, :string
    field :packaging, :string, default: ""
    field :weight, :string, default: ""

    # How many a given storage holds. Only set by the stock queries.
    field :quantity, :integer, virtual: true

    has_many :items, Item

    timestamps format: :utc_datetime
  end

  def changeset(schema \\ %__MODULE__{}, attrs) do
    schema
    |> cast(attrs, [:name, :packaging, :weight])
    |> validate_required([:name, :packaging, :weight])
    |> update_change(:name, &normalize/1)
    |> update_change(:packaging, &normalize/1)
    |> update_change(:weight, &(&1 |> normalize() |> String.replace(" ", "")))
    |> validate_format(:weight, @weight_format, message: "use número e unidade, ex.: 1KG")
    |> unique_constraint(:name,
      name: "products_description_index",
      message: "este item já existe"
    )
  end

  def delete_changeset(product) do
    product
    |> change()
    |> foreign_key_constraint(:quantity,
      name: "storage_items_product_id_fkey",
      message: "ainda tem quantidade"
    )
  end

  @doc """
  The full description, e.g. "ARROZ SACO 1KG".
  """
  def description(%{name: name, packaging: packaging, weight: weight}) do
    [name, packaging, weight] |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(" ")
  end

  defp normalize(text) do
    text |> String.normalize(:nfc) |> String.split() |> Enum.join(" ") |> String.upcase()
  end
end
