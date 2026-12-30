defmodule RefoodWeb.InventoriesLiveTest do
  use RefoodWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Refood.AccountsFixtures
  import Refood.Factory

  alias Refood.Inventory.Storages
  alias Refood.Repo

  describe "access" do
    test "volunteers can open an inventory but not manage them", %{conn: conn} do
      storage = insert(:storage, name: "CAVE")
      conn = log_in_user(conn, user_fixture(%{role: :shift}))
      {:ok, lv, html} = live(conn, ~p"/inventories")

      assert html =~ "CAVE"
      refute html =~ "Criar inventário"
      refute html =~ "Alterar nome"
      refute html =~ "Eliminar"

      assert render_click(lv, "show-new-storage") =~ "Proibido"
      assert render_click(lv, "show-rename-storage", %{id: storage.id}) =~ "Proibido"
      assert render_click(lv, "delete-storage", %{id: storage.id}) =~ "Proibido"
      assert [_] = Storages.list_storages()

      lv |> element("#storage-#{storage.id} td:first-child") |> render_click()
      assert_redirect(lv, ~p"/inventories/#{storage.id}")
    end

    test "anonymous users are sent to log in", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/users/log_in"}}} = live(conn, ~p"/inventories")
    end

    test "admins have access", %{conn: conn} do
      admin = user_fixture() |> Ecto.Changeset.change(role: :admin) |> Repo.update!()

      assert {:ok, _lv, html} = conn |> log_in_user(admin) |> live(~p"/inventories")
      assert html =~ "Nenhum inventário encontrado."
    end
  end

  describe "as a manager" do
    setup %{conn: conn} do
      %{conn: log_in_user(conn, user_fixture(%{role: :manager}))}
    end

    test "creates an inventory", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/inventories")

      lv |> element("button", "Criar inventário") |> render_click()
      assert lv |> form("#storage-form", storage: %{name: ""}) |> render_submit() =~ "não pode"

      lv |> form("#storage-form", storage: %{name: "Cave"}) |> render_submit()

      assert render(lv) =~ "Inventário criado."
      assert has_element?(lv, "#storages", "CAVE")
      refute has_element?(lv, "#storage-form")
    end

    test "shows an error for a repeated name", %{conn: conn} do
      insert(:storage, name: "CAVE")
      {:ok, lv, _html} = live(conn, ~p"/inventories")

      lv |> element("button", "Criar inventário") |> render_click()

      assert lv |> form("#storage-form", storage: %{name: "cave"}) |> render_submit() =~
               "já está em uso"
    end

    test "renames from the row menu", %{conn: conn} do
      storage = insert(:storage, name: "CAVE")
      {:ok, lv, _html} = live(conn, ~p"/inventories")

      lv |> element("#storage-#{storage.id} a", "Alterar nome") |> render_click()
      assert has_element?(lv, ~s(#storage-form input[value="CAVE"]))

      lv |> form("#storage-form", storage: %{name: "Cozinha"}) |> render_submit()

      assert has_element?(lv, "#storage-#{storage.id}", "COZINHA")
      refute has_element?(lv, "#storage-form")
    end

    test "deletes from the row menu after confirming", %{conn: conn} do
      storage = insert(:storage, name: "CAVE")
      {:ok, lv, _html} = live(conn, ~p"/inventories")

      assert has_element?(lv, "#storage-#{storage.id} a.text-rose-600", "Eliminar inventário")
      refute has_element?(lv, "#storage-#{storage.id} a.text-rose-600", "Alterar nome")

      lv |> element("#storage-#{storage.id} a", "Eliminar inventário") |> render_click()
      assert has_element?(lv, "#confirm-delete-storage", "CAVE")
      assert [_] = Storages.list_storages()

      render_click(lv, "delete-storage", %{id: storage.id})

      refute has_element?(lv, "#storage-#{storage.id}")
      assert Storages.list_storages() == []
    end

    test "keeps an inventory that still has products", %{conn: conn} do
      %{storage: storage} = insert(:item)
      {:ok, lv, _html} = live(conn, ~p"/inventories")

      assert render_click(lv, "delete-storage", %{id: storage.id}) =~ "ainda tem produtos"
      assert has_element?(lv, "#storage-#{storage.id}")
    end
  end
end
