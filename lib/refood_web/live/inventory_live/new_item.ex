defmodule RefoodWeb.InventoryLive.NewItem do
  @moduledoc """
  Adds an item to the catalog.
  """
  use RefoodWeb, :live_component

  alias Refood.Inventory.Product
  alias Refood.Inventory.Products

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign_new(:form, fn %{name: name} -> to_form(Products.change(%Product{name: name})) end)

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.modal show id={@id} on_cancel={@on_cancel} size={:md}>
        <:header>Criar item</:header>
        <:footer>
          <div class="flex justify-end gap-3">
            <.button type="button" variant={:ghost} phx-click={@on_cancel}>Cancelar</.button>
            <.button type="submit" form="new-item-form" phx-disable-with="A criar...">
              Criar item
            </.button>
          </div>
        </:footer>

        <.record_form
          :let={rf}
          id="new-item-form"
          for={@form}
          phx-target={@myself}
          phx-change="validate"
          phx-submit="create-item"
        >
          <.item_fields rf={rf} />
        </.record_form>
      </.modal>
    </div>
    """
  end

  @doc """
  The fields that describe an item, with a preview of how it will be listed.
  """
  attr :rf, :map, required: true

  def item_fields(assigns) do
    ~H"""
    <.section title="Item">
      <.field rf={@rf} name={:name} label="Nome" placeholder="ARROZ" required />
      <.field rf={@rf} name={:packaging} label="Embalagem" placeholder="SACO" width={:md} required />
      <.field rf={@rf} name={:weight} label="Peso" placeholder="1KG" width={:sm} required />
      <p class="text-sm text-zinc-500">
        Aparece na lista como:
        <span id="item-preview" class="font-semibold text-zinc-900">{preview(@rf.form)}</span>
      </p>
    </.section>
    """
  end

  defp preview(form) do
    case form.source |> Ecto.Changeset.apply_changes() |> Product.description() do
      "" -> "—"
      description -> description
    end
  end

  @impl true
  def handle_event("validate", %{"product" => attrs}, socket) do
    form = %Product{} |> Products.change(attrs) |> to_form(action: :validate)

    {:noreply, assign(socket, form: form)}
  end

  @impl true
  def handle_event("create-item", %{"product" => attrs}, socket) do
    with {:ok, socket} <- authorize(socket, [:shift, :manager, :admin]) do
      case Products.register(attrs) do
        {:ok, product} ->
          send(self(), {:item_created, product})
          {:noreply, socket}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply, assign(socket, form: to_form(changeset))}
      end
    end
  end
end
