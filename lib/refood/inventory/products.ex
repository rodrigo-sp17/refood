defmodule Refood.Inventory.Products do
  @moduledoc """
  Manages the product catalog, shared by every storage.
  """
  import Ecto.Query

  alias Refood.Inventory.Item
  alias Refood.Inventory.Product
  alias Refood.Repo

  def register(attrs) do
    attrs
    |> Product.changeset()
    |> Repo.insert()
  end

  def get!(product_id) do
    Repo.get!(Product, product_id)
  end

  def change(product \\ %Product{}, attrs \\ %{}) do
    Product.changeset(product, attrs)
  end

  def update(product, attrs) do
    Product.changeset(product, attrs)
    |> Repo.update()
  end

  @doc """
  How many of a product there are, across every storage.
  """
  def total_quantity(product) do
    Repo.one(from i in Item, where: i.product_id == ^product.id, select: sum(i.quantity)) || 0
  end

  @doc """
  Deletes a product. Refuses with an error changeset while any storage holds it.
  """
  def delete(product) do
    Repo.transaction(fn ->
      Repo.delete_all(from i in Item, where: i.product_id == ^product.id and i.quantity == 0)

      case product |> Product.delete_changeset() |> Repo.delete() do
        {:ok, deleted} -> deleted
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end
end
