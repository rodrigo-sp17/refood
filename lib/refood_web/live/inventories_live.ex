defmodule RefoodWeb.InventoriesLive do
  @moduledoc """
  Lists the inventory locations. Only managers and admins can change them.
  """
  use RefoodWeb, :live_view

  alias Refood.Inventory.Storages
  alias RefoodWeb.InventoriesLive.StorageForm

  @impl true
  def mount(_params, _session, socket) do
    assigns = [
      storages: Storages.list_storages(),
      selected_storage: nil,
      view_to_show: nil
    ]

    {:ok, assign(socket, assigns)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.live_component
      :if={@view_to_show == :new_storage}
      module={StorageForm}
      id="new-storage"
      current_user={@current_user}
      on_cancel={JS.push("hide-view")}
    />

    <.live_component
      :if={@view_to_show == :rename_storage}
      module={StorageForm}
      id="rename-storage"
      storage={@selected_storage}
      current_user={@current_user}
      on_cancel={JS.push("hide-view")}
    />

    <.confirmation_modal
      :if={@view_to_show == :confirm_delete_storage}
      id="confirm-delete-storage"
      type={:delete}
      question={"Eliminar o inventário \"#{@selected_storage.name}\"?"}
      confirm_text="Eliminar"
      deny_text="Cancelar"
      on_confirm={JS.push("delete-storage", value: %{id: @selected_storage.id})}
      on_cancel={JS.push("hide-view")}
    />

    <.header>
      Inventários
      <:actions>
        <.button :if={@current_user.role in [:admin, :manager]} phx-click="show-new-storage">
          Criar inventário
        </.button>
      </:actions>
    </.header>

    <.table
      :if={@storages != []}
      id="storages"
      rows={@storages}
      row_id={&"storage-#{&1.id}"}
      row_click={&JS.navigate(~p"/inventories/#{&1.id}")}
    >
      <:col :let={storage} label="Nome">{storage.name}</:col>
      <:action :let={storage}>
        <.dropdown
          :if={@current_user.role in [:admin, :manager]}
          id={"dropdown-" <> storage.id}
          position={:beside}
        >
          <:link on_click={JS.push("show-rename-storage", value: %{id: storage.id})}>
            Alterar nome
          </:link>
          <:link destructive on_click={JS.push("confirm-delete-storage", value: %{id: storage.id})}>
            Eliminar inventário
          </:link>
        </.dropdown>
      </:action>
    </.table>
    <div :if={@storages == []} class="mt-11 py-6 text-center text-sm text-zinc-500">
      Nenhum inventário encontrado.
    </div>
    """
  end

  @impl true
  def handle_event("hide-view", _params, socket) do
    {:noreply, hide_view(socket)}
  end

  @impl true
  def handle_event("show-new-storage", _params, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      {:noreply, assign(socket, view_to_show: :new_storage)}
    end
  end

  @impl true
  def handle_event("show-rename-storage", %{"id" => id}, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      {:noreply,
       assign(socket, view_to_show: :rename_storage, selected_storage: Storages.get_storage!(id))}
    end
  end

  @impl true
  def handle_event("confirm-delete-storage", %{"id" => id}, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      {:noreply,
       assign(socket,
         view_to_show: :confirm_delete_storage,
         selected_storage: Storages.get_storage!(id)
       )}
    end
  end

  @impl true
  def handle_event("delete-storage", %{"id" => id}, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      socket =
        case id |> Storages.get_storage!() |> Storages.delete() do
          {:ok, _storage} ->
            put_flash(socket, :info, "Inventário eliminado.")

          {:error, %Ecto.Changeset{}} ->
            put_flash(
              socket,
              :error,
              "Não é possível eliminar um inventário que ainda tem produtos."
            )
        end

      {:noreply, socket |> reload() |> hide_view()}
    end
  end

  @impl true
  def handle_info({:storage_created, _storage}, socket) do
    {:noreply, socket |> put_flash(:info, "Inventário criado.") |> reload() |> hide_view()}
  end

  @impl true
  def handle_info({:storage_updated, _storage}, socket) do
    {:noreply, socket |> put_flash(:info, "Inventário guardado.") |> reload() |> hide_view()}
  end

  defp reload(socket), do: assign(socket, storages: Storages.list_storages())

  defp hide_view(socket), do: assign(socket, view_to_show: nil, selected_storage: nil)
end
