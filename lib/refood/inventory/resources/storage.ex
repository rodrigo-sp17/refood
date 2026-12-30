defmodule Refood.Inventory.Storage do
  use Refood.Schema

  alias Refood.Inventory.Item

  schema "storages" do
    field :name, :string

    has_many :items, Item

    timestamps format: :utc_datetime
  end

  def changeset(schema \\ %__MODULE__{}, attrs) do
    schema
    |> cast(attrs, [:name])
    |> validate_required(:name)
    |> update_change(:name, &String.upcase/1)
  end

  def delete_changeset(storage) do
    storage
    |> change()
    |> no_assoc_constraint(:items, message: "ainda tem produtos")
  end
end
