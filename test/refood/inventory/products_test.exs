defmodule Refood.Inventory.ProductsTest do
  use Refood.DataCase, async: true

  alias Refood.Inventory.Product
  alias Refood.Inventory.Products

  @attrs %{"name" => " arroz  agulha", "packaging" => "saco", "weight" => "1 KG"}

  test "register/1 standardizes the description" do
    assert {:ok, product} = Products.register(@attrs)
    assert Product.description(product) == "ARROZ AGULHA SACO 1KG"

    assert {:ok, %{weight: "500ML"}} = Products.register(%{@attrs | "weight" => "500ml"})
  end

  test "register/1 requires every part, and a weight with a unit" do
    assert {:error, changeset} = Products.register(%{})
    assert %{name: [_], packaging: [_], weight: [_]} = errors_on(changeset)

    for weight <- ["1", "KG", "muito", "500g/ml"] do
      assert {:error, changeset} = Products.register(%{@attrs | "weight" => weight})
      assert %{weight: [_]} = errors_on(changeset)
    end
  end

  test "the same description can't be repeated, but another weight can" do
    {:ok, _} = Products.register(@attrs)

    assert {:error, changeset} =
             Products.register(%{
               "name" => "ARROZ Agulha",
               "packaging" => "SACO",
               "weight" => "1kg"
             })

    assert "este item já existe" in errors_on(changeset).name
    assert {:ok, _} = Products.register(%{@attrs | "weight" => "5KG"})
  end

  test "delete/1 only deletes products no storage holds" do
    product = insert(:product)
    insert(:item, product: product, quantity: 0)
    held = insert(:item, product: product, quantity: 2)

    assert Products.total_quantity(product) == 2
    assert {:error, %Ecto.Changeset{}} = Products.delete(product)

    Repo.update!(Ecto.Changeset.change(held, quantity: 0))
    assert {:ok, _} = Products.delete(product)
    refute Repo.get(Product, product.id)
  end
end
