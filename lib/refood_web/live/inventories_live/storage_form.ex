defmodule RefoodWeb.InventoriesLive.StorageForm do
  @moduledoc """
  Creates an inventory location or, when given a `storage`, renames it.
  """
  use RefoodWeb, :live_component

  alias Refood.Inventory.Storage
  alias Refood.Inventory.Storages

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign_new(:storage, fn -> %Storage{} end)
      |> assign_new(:form, fn %{storage: storage} -> to_form(Storages.change(storage)) end)

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.modal show id={@id} on_cancel={@on_cancel} size={:md}>
        <:header>{if @storage.id, do: "Alterar nome", else: "Criar inventário"}</:header>
        <:footer>
          <div class="flex justify-end gap-3">
            <.button type="button" variant={:ghost} phx-click={@on_cancel}>Cancelar</.button>
            <.button type="submit" form="storage-form" phx-disable-with="A guardar...">
              {if @storage.id, do: "Guardar", else: "Criar inventário"}
            </.button>
          </div>
        </:footer>

        <.record_form
          :let={rf}
          id="storage-form"
          for={@form}
          phx-target={@myself}
          phx-change="validate"
          phx-submit="save"
        >
          <.section title="Inventário">
            <.field rf={rf} name={:name} label="Nome" width={:md} required />
          </.section>
        </.record_form>
      </.modal>
    </div>
    """
  end

  @impl true
  def handle_event("validate", %{"storage" => attrs}, socket) do
    form = socket.assigns.storage |> Storages.change(attrs) |> to_form(action: :validate)

    {:noreply, assign(socket, form: form)}
  end

  @impl true
  def handle_event("save", %{"storage" => attrs}, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      case save(socket.assigns.storage, attrs) do
        {:ok, message} ->
          send(self(), message)
          {:noreply, socket}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply, assign(socket, form: to_form(changeset))}
      end
    end
  end

  defp save(%Storage{id: nil}, attrs) do
    with {:ok, storage} <- Storages.create(attrs), do: {:ok, {:storage_created, storage}}
  end

  defp save(storage, attrs) do
    with {:ok, storage} <- Storages.update(storage, attrs), do: {:ok, {:storage_updated, storage}}
  end
end
