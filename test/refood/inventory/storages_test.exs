defmodule Refood.Inventory.StoragesTest do
  use Refood.DataCase, async: true

  alias Refood.Inventory.Storages

  test "list_storages/0 orders by name" do
    insert(:storage, name: "COZINHA")
    insert(:storage, name: "ARMAZÉM")

    assert ["ARMAZÉM", "COZINHA"] = Enum.map(Storages.list_storages(), & &1.name)
  end

  test "create/1 uppercases the name and requires it" do
    assert {:ok, %{name: "ARMAZÉM"}} = Storages.create(%{"name" => "armazém"})
    assert {:error, changeset} = Storages.create(%{"name" => " "})
    assert "can't be blank" in errors_on(changeset).name
  end

  test "names cannot be repeated" do
    insert(:storage, name: "COZINHA")
    other = insert(:storage, name: "ARMAZÉM")

    assert {:error, changeset} = Storages.create(%{"name" => "cozinha"})
    assert "has already been taken" in errors_on(changeset).name
    assert {:error, _} = Storages.update(other, %{"name" => "cozinha"})
  end

  test "update/2 renames, and accepts the unchanged name" do
    storage = insert(:storage, name: "COZINHA")

    assert {:ok, %{name: "COZINHA"}} = Storages.update(storage, %{"name" => "cozinha"})
    assert {:ok, %{name: "CAVE"}} = Storages.update(storage, %{"name" => "cave"})
    assert {:error, _} = Storages.update(storage, %{"name" => ""})
  end

  test "delete/1 only deletes empty storages" do
    empty = insert(:storage, name: "CAVE")
    insert(:item, storage: empty, quantity: 0)
    %{storage: used} = insert(:item)

    assert {:ok, _} = Storages.delete(empty)
    assert {:error, changeset} = Storages.delete(used)
    assert "ainda tem produtos" in errors_on(changeset).items
    assert [%{id: id}] = Storages.list_storages()
    assert id == used.id
  end

  describe "list_stock/2" do
    setup do
      %{storage: insert(:storage)}
    end

    defp names({products, _more?}), do: Enum.map(products, & &1.name)

    test "is alphabetical, with this storage's quantities", %{storage: storage} do
      rice = insert(:product, name: "ARROZ")
      beans = insert(:product, name: "FEIJÃO")
      insert(:item, storage: storage, product: beans, quantity: 7)
      insert(:item, product: rice, quantity: 3)

      assert {[%{name: "ARROZ", quantity: 0}, %{name: "FEIJÃO", quantity: 7}], false} =
               Storages.list_stock(storage.id)

      assert ["FEIJÃO"] = storage.id |> Storages.list_stock(in_stock: true) |> names()
    end

    test "searches every word, ignoring case and accents", %{storage: storage} do
      insert(:product, name: "FEIJÃO", packaging: "LATA", weight: "500G")
      insert(:product, name: "FEIJÃO", packaging: "SACO", weight: "1KG")
      insert(:product, name: "100% SUMO", packaging: "PACOTE", weight: "1L")

      search =
        &(storage.id
          |> Storages.list_stock(search: &1)
          |> elem(0)
          |> Enum.map(fn p -> p.packaging end))

      assert search.("feijao") == ["LATA", "SACO"]
      assert search.("Feijão 500G") == ["LATA"]
      assert search.("%") == ["PACOTE"]
      assert search.("massa") == []
    end

    test "pages without gaps or repeats", %{storage: storage} do
      for weight <- ~w(1KG 2KG 3KG),
          name <- ~w(MASSA ARROZ),
          do: insert(:product, name: name, weight: weight)

      {first, true} = Storages.list_stock(storage.id, limit: 4)
      {second, false} = Storages.list_stock(storage.id, limit: 4, after: List.last(first))

      assert Enum.map(first ++ second, &{&1.name, &1.weight}) ==
               for(name <- ~w(ARROZ MASSA), weight <- ~w(1KG 2KG 3KG), do: {name, weight})
    end
  end

  describe "quantities" do
    setup do
      %{storage: insert(:storage), product: insert(:product)}
    end

    test "adjust from nothing and never go below 0", %{storage: s, product: p} do
      assert {:ok, %{quantity: 0}} = Storages.adjust_quantity(s.id, p.id, -1)
      assert {:ok, %{quantity: 1}} = Storages.adjust_quantity(s.id, p.id, 1)
      assert {:ok, %{quantity: 2}} = Storages.adjust_quantity(s.id, p.id, 1)
      assert {:ok, %{quantity: 0}} = Storages.adjust_quantity(s.id, p.id, -5)
      assert Storages.get_stock!(s.id, p.id).quantity == 0
    end

    test "can be set, only to valid numbers", %{storage: s, product: p} do
      assert {:ok, %{quantity: 12}} = Storages.set_quantity(s.id, p.id, "12")
      assert {:ok, %{quantity: 0}} = Storages.set_quantity(s.id, p.id, "0")
      assert {:ok, %{quantity: 999_999}} = Storages.set_quantity(s.id, p.id, "999999")
      assert {:ok, %{quantity: 999_999}} = Storages.adjust_quantity(s.id, p.id, 1)

      for invalid <- ["-1", "1.5", "abc", "1000000", "99999999999999"] do
        assert {:error, %Ecto.Changeset{}} = Storages.set_quantity(s.id, p.id, invalid)
      end

      assert Storages.get_stock!(s.id, p.id).quantity == 999_999
    end
  end
end
