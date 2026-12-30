defmodule RefoodWeb.InventoryLiveTest do
  use RefoodWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Refood.AccountsFixtures
  import Refood.Factory

  alias Refood.Inventory.Product
  alias Refood.Inventory.Storages
  alias Refood.Repo

  setup %{conn: conn} = context do
    role = Map.get(context, :role, :shift)
    %{conn: log_in_user(conn, user_fixture(%{role: role})), storage: insert(:storage)}
  end

  defp open_item(conn, storage, product) do
    {:ok, lv, _html} = live(conn, ~p"/inventories/#{storage.id}")
    lv |> element("#item-#{product.id} td:first-child") |> render_click()
    lv
  end

  defp quantity(storage, product), do: Storages.get_stock!(storage.id, product.id).quantity

  describe "table" do
    test "shows id, quantity and description", %{conn: conn, storage: storage} do
      product = insert(:product, name: "ARROZ")
      insert(:item, storage: storage, product: product, quantity: 42)

      {:ok, lv, _html} = live(conn, ~p"/inventories/#{storage.id}")

      row = "#item-#{product.id}"
      assert has_element?(lv, row, String.slice(product.id, 0, 8))
      assert has_element?(lv, row, "42")
      assert has_element?(lv, row, "ARROZ SACO 1KG")
    end

    test "greys out the whole row when there is no quantity", %{conn: conn, storage: storage} do
      product = insert(:product)
      lv = open_item(conn, storage, product)
      row = "#item-#{product.id}"

      assert has_element?(lv, row <> ".text-zinc-400")
      refute has_element?(lv, row <> " .text-zinc-900")

      lv |> element("button[aria-label=Aumentar]") |> render_click()
      refute has_element?(lv, row <> ".text-zinc-400")
      assert has_element?(lv, row <> " .text-zinc-900")
    end

    test "searches and filters by quantity", %{conn: conn, storage: storage} do
      rice = insert(:product, name: "ARROZ")
      beans = insert(:product, name: "FEIJÃO")
      insert(:item, storage: storage, product: beans, quantity: 1)
      {:ok, lv, _html} = live(conn, ~p"/inventories/#{storage.id}")

      lv |> element("#table-search-input") |> render_keyup(%{value: "arr"})
      assert has_element?(lv, "#item-#{rice.id}")
      refute has_element?(lv, "#item-#{beans.id}")

      lv |> element("#in-stock-filter") |> render_click()
      assert has_element?(lv, "#items-empty")

      render_click(lv, "on-reset-filter")
      refute has_element?(lv, "#item-#{rice.id}")
      assert has_element?(lv, "#item-#{beans.id}")
    end

    test "loads more when scrolled to the bottom", %{conn: conn, storage: storage} do
      for n <- 100..159, do: insert(:product, name: "ITEM #{n}")
      {:ok, lv, html} = live(conn, ~p"/inventories/#{storage.id}")

      assert html =~ "ITEM 149"
      refute html =~ "ITEM 150"

      html = lv |> element("#items") |> render_hook("load-more")
      assert html =~ "ITEM 159"
      refute has_element?(lv, "#items[phx-viewport-bottom]")
    end
  end

  describe "as a volunteer" do
    test "changes the quantity", %{conn: conn, storage: storage} do
      product = insert(:product)
      lv = open_item(conn, storage, product)

      assert has_element?(lv, "button[aria-label=Diminuir][disabled]")
      lv |> element("button[aria-label=Aumentar]") |> render_click()
      lv |> element("button[aria-label=Aumentar]") |> render_click()
      lv |> element("button[aria-label=Diminuir]") |> render_click()
      assert quantity(storage, product) == 1

      lv |> form("#quantity-form", quantity: "25") |> render_change()
      assert quantity(storage, product) == 25
      assert has_element?(lv, "#item-#{product.id}", "25")

      assert lv |> form("#quantity-form", quantity: "-3") |> render_change() =~ "Não guardado"
      lv |> form("#quantity-form", quantity: "") |> render_change()
      assert quantity(storage, product) == 25
    end

    test "creates an item and goes on to its quantity", %{conn: conn, storage: storage} do
      {:ok, lv, _html} = live(conn, ~p"/inventories/#{storage.id}")
      lv |> element("#table-search-input") |> render_keyup(%{value: "massa"})
      lv |> element("button", "Criar item") |> render_click()
      assert has_element?(lv, ~s(#new-item-form input[value="massa"]))

      attrs = %{name: "massa", packaging: "pacote", weight: "500g"}
      lv |> form("#new-item-form", product: attrs) |> render_change()
      assert has_element?(lv, "#item-preview", "MASSA PACOTE 500G")
      lv |> form("#new-item-form", product: attrs) |> render_submit()

      assert has_element?(lv, "#item-details", "MASSA PACOTE 500G")
      lv |> element("button[aria-label=Aumentar]") |> render_click()
      render_click(lv, "hide-view")

      assert has_element?(lv, "#items tr", "MASSA PACOTE 500G")
      refute has_element?(lv, "#items-empty")
    end

    test "can't create a repeated item", %{conn: conn, storage: storage} do
      insert(:product, name: "ARROZ")
      {:ok, lv, _html} = live(conn, ~p"/inventories/#{storage.id}")
      lv |> element("button", "Criar item") |> render_click()

      attrs = %{name: "arroz", packaging: "Saco", weight: "1kg"}
      html = lv |> form("#new-item-form", product: attrs) |> render_submit()

      assert html =~ "este item já existe"
    end

    test "can't edit or delete an item", %{conn: conn, storage: storage} do
      product = insert(:product)
      lv = open_item(conn, storage, product)

      refute has_element?(lv, "#item-details a", "Editar")
      assert render_click(lv, "confirm-delete-item") =~ "Proibido"
      assert render_click(lv, "delete-item", %{id: product.id}) =~ "Proibido"
      assert Repo.get(Product, product.id)
    end
  end

  describe "as a manager" do
    @describetag role: :manager

    test "edits an item", %{conn: conn, storage: storage} do
      product = insert(:product, name: "AROZ")
      lv = open_item(conn, storage, product)

      lv |> element("#item-details a", "Editar") |> render_click()
      lv |> form("#edit-item-form", product: %{name: "arroz"}) |> render_submit()
      render_click(lv, "hide-view")

      assert has_element?(lv, "#item-#{product.id}", "ARROZ SACO 1KG")
    end

    test "deletes only when no inventory holds it", %{conn: conn, storage: storage} do
      product = insert(:product)
      elsewhere = insert(:item, product: product, quantity: 3)
      lv = open_item(conn, storage, product)

      lv |> element("#item-details a", "Editar") |> render_click()
      assert has_element?(lv, "button[disabled]", "Eliminar item")
      assert render_click(lv, "delete-item", %{id: product.id}) =~ "ainda tem quantidade"

      {:ok, _} = Storages.set_quantity(elsewhere.storage_id, product.id, 0)
      lv = open_item(conn, storage, product)
      lv |> element("#item-details a", "Editar") |> render_click()
      lv |> element("button", "Eliminar item") |> render_click()
      assert has_element?(lv, "#confirm-delete-item")
      render_click(lv, "delete-item", %{id: product.id})

      refute Repo.get(Product, product.id)
      refute has_element?(lv, "#item-#{product.id}")
    end

    test "zeroed items leave the quantity filter on closing", %{conn: conn, storage: storage} do
      item = insert(:item, storage: storage, quantity: 1)
      {:ok, lv, _html} = live(conn, ~p"/inventories/#{storage.id}")
      lv |> element("#in-stock-filter") |> render_click()
      lv |> element("#item-#{item.product_id} td:first-child") |> render_click()
      lv |> element("button[aria-label=Diminuir]") |> render_click()

      assert has_element?(lv, "#item-#{item.product_id}")
      render_click(lv, "hide-view")
      refute has_element?(lv, "#item-#{item.product_id}")
    end
  end

  describe "import" do
    defp choose_file(conn, storage, content, name \\ "itens.csv") do
      {:ok, lv, _html} = live(conn, ~p"/inventories/#{storage.id}")
      lv |> element("#items-menu-dropdown a", "Importar CSV") |> render_click()

      upload =
        file_input(lv, "#import-items-form", :file, [
          %{name: name, content: content, type: MIME.from_path(name)}
        ])

      {lv, upload}
    end

    defp import_file(conn, storage, content) do
      {lv, upload} = choose_file(conn, storage, content)
      render_upload(upload, "itens.csv")
      lv |> form("#import-items-form") |> render_submit()
      lv
    end

    @tag role: :manager
    test "creates the items and shows what happened", %{conn: conn, storage: storage} do
      lv = import_file(conn, storage, "nome,embalagem,peso\nMel,frasco,500G\nSal,pacote,muito\n")

      assert has_element?(lv, "#import-result", "1 item criado")
      assert has_element?(lv, "#import-errors", "Linha 3:")
      assert has_element?(lv, "#items", "MEL FRASCO 500G")
    end

    @tag role: :manager
    test "explains a file without the columns", %{conn: conn, storage: storage} do
      lv = import_file(conn, storage, "nome\nMel\n")
      assert has_element?(lv, "#import-items-form", "Faltam as colunas embalagem, peso")
    end

    @tag role: :manager
    test "refuses other kinds of file", %{conn: conn, storage: storage} do
      {lv, upload} = choose_file(conn, storage, "x", "itens.xlsx")
      assert {:error, [[_ref, :not_accepted]]} = render_upload(upload, "itens.xlsx")
      assert has_element?(lv, "button[form=import-items-form][disabled]")
    end

    test "is not available to shift users", %{conn: conn, storage: storage} do
      {:ok, lv, _html} = live(conn, ~p"/inventories/#{storage.id}")
      refute has_element?(lv, "#items-menu")

      render_click(lv, "show-import-items")
      refute has_element?(lv, "#import-items-form")
    end
  end
end
