defmodule Refood.Inventory.Storages do
  @moduledoc """
  Manages the storages and how many of each product they hold.
  """
  import Ecto.Changeset, only: [unsafe_validate_unique: 3]
  import Ecto.Query

  alias Refood.Inventory.Item
  alias Refood.Inventory.Product
  alias Refood.Inventory.Storage
  alias Refood.Repo

  @page_size 50

  # Same length, position by position: the first is replaced by the second.
  @accented "ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ"
  @unaccented "AAAAAEEEEIIIIOOOOOUUUUCN"

  # --- Storages ---

  def create(attrs) do
    %Storage{}
    |> change(attrs)
    |> Repo.insert()
  end

  def update(storage, attrs) do
    storage
    |> change(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a storage. Refuses with an error changeset while it still holds products.
  """
  def delete(storage) do
    Repo.transaction(fn ->
      Repo.delete_all(from i in Item, where: i.storage_id == ^storage.id and i.quantity == 0)

      case storage |> Storage.delete_changeset() |> Repo.delete() do
        {:ok, deleted} -> deleted
        {:error, changeset} -> Repo.rollback(changeset)
      end
    end)
  end

  def change(storage \\ %Storage{}, attrs \\ %{}) do
    storage
    |> Storage.changeset(attrs)
    |> unsafe_validate_unique(:name, Repo)
  end

  def list_storages do
    Repo.all(from s in Storage, order_by: s.name)
  end

  def get_storage!(storage_id) when is_binary(storage_id) do
    Repo.get!(Storage, storage_id)
  end

  # --- Stock ---

  @doc """
  Lists a page of the catalog in alphabetical order, each product with the
  `quantity` this storage holds. Returns `{products, more?}`.

  ## Options

    * `:search` - keeps products matching every word, ignoring case and accents
    * `:in_stock` - when true, keeps only products with a quantity above 0
    * `:after` - the last product of the previous page
    * `:limit` - the page size
  """
  def list_stock(storage_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, @page_size)

    products =
      storage_id
      |> stock_query()
      |> search(Keyword.get(opts, :search, ""))
      |> in_stock(Keyword.get(opts, :in_stock, false))
      |> after_product(Keyword.get(opts, :after))
      |> order_by([p], [p.name, p.packaging, p.weight, p.id])
      |> limit(^(limit + 1))
      |> Repo.all()

    {Enum.take(products, limit), length(products) > limit}
  end

  @doc """
  Gets a product with the `quantity` this storage holds.
  """
  def get_stock!(storage_id, product_id) do
    storage_id |> stock_query() |> where([p], p.id == ^product_id) |> Repo.one!()
  end

  @doc """
  Sets how many of a product a storage holds.
  """
  def set_quantity(storage_id, product_id, quantity) do
    upsert_quantity(storage_id, product_id, quantity, {:replace, [:quantity, :updated_at]})
  end

  @doc """
  Adds `delta` to the quantity, stopping at 0. Atomic, so that people counting
  at the same time don't overwrite each other.
  """
  def adjust_quantity(storage_id, product_id, delta) when is_integer(delta) do
    now = NaiveDateTime.utc_now(:second)

    on_conflict =
      from i in Item,
        update: [
          set: [
            quantity:
              fragment(
                "LEAST(GREATEST(? + ?, 0), ?)",
                i.quantity,
                ^delta,
                ^Item.max_quantity()
              ),
            updated_at: ^now
          ]
        ]

    upsert_quantity(storage_id, product_id, max(delta, 0), on_conflict)
  end

  defp upsert_quantity(storage_id, product_id, quantity, on_conflict) do
    %Item{storage_id: storage_id, product_id: product_id}
    |> Item.quantity_changeset(%{quantity: quantity})
    |> Repo.insert(
      on_conflict: on_conflict,
      conflict_target: [:storage_id, :product_id],
      returning: [:id, :quantity]
    )
  end

  defp stock_query(storage_id) do
    from p in Product,
      left_join: i in Item,
      on: i.product_id == p.id and i.storage_id == ^storage_id,
      select_merge: %{quantity: coalesce(i.quantity, 0)}
  end

  defp search(query, text) do
    text
    |> String.split()
    |> Enum.reduce(query, fn word, query ->
      pattern = "%#{word |> unaccent() |> escape_like()}%"

      where(
        query,
        [p],
        fragment(
          "translate(upper(? || ' ' || ? || ' ' || ?), ?, ?) LIKE ?",
          p.name,
          p.packaging,
          p.weight,
          @accented,
          @unaccented,
          ^pattern
        )
      )
    end)
  end

  defp unaccent(text) do
    text |> String.normalize(:nfd) |> String.replace(~r/\p{Mn}/u, "") |> String.upcase()
  end

  defp escape_like(text), do: String.replace(text, ["\\", "%", "_"], &"\\#{&1}")

  defp in_stock(query, true), do: where(query, [_p, i], i.quantity > 0)
  defp in_stock(query, _), do: query

  defp after_product(query, nil), do: query

  defp after_product(query, product) do
    where(
      query,
      [p],
      fragment(
        "(?, ?, ?, ?) > (?, ?, ?, ?)",
        p.name,
        p.packaging,
        p.weight,
        p.id,
        ^product.name,
        ^product.packaging,
        ^product.weight,
        type(^product.id, :binary_id)
      )
    )
  end
end
