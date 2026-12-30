defmodule RefoodWeb.InventoryLive.ItemDetails do
  @moduledoc """
  Changes the quantity of an item, saving as you go. Managers can also switch to
  editing the item itself.
  """
  use RefoodWeb, :live_component

  import RefoodWeb.InventoryLive.NewItem, only: [item_fields: 1]

  alias Refood.Inventory.Product
  alias Refood.Inventory.Products
  alias Refood.Inventory.Storages

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign(manager?: assigns.current_user.role in [:manager, :admin])
      |> assign_new(:mode, fn -> :read end)
      |> assign_new(:quantity_error, fn -> nil end)

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.modal
        show
        id={@id}
        on_cancel={@on_cancel}
        edit={if @manager?, do: @mode == :edit}
        target={@myself}
        size={:md}
      >
        <:header>{Product.description(@item)}</:header>
        <:subtitle>{@storage.name}</:subtitle>
        <:footer :if={@mode == :edit}>
          <.form_actions
            form={@form}
            submit_form="edit-item-form"
            target={@myself}
            submit_label="Guardar item"
          />
        </:footer>

        <div :if={@mode == :read} class="flex flex-col items-center gap-4 py-4">
          <label for="item-quantity" class="text-sm font-semibold text-zinc-600">Quantidade</label>
          <div class="flex items-center gap-4">
            <.quantity_button
              icon="hero-minus"
              label="Diminuir"
              event="decrement"
              target={@myself}
              disabled={@item.quantity == 0}
            />
            <form
              id="quantity-form"
              phx-change="set-quantity"
              phx-submit="set-quantity"
              phx-target={@myself}
            >
              <input
                id="item-quantity"
                name="quantity"
                type="text"
                inputmode="numeric"
                autocomplete="off"
                value={@item.quantity}
                phx-debounce="400"
                onfocus="this.select()"
                aria-invalid={@quantity_error && "true"}
                aria-describedby="item-quantity-status"
                class="h-16 w-36 rounded-lg border border-zinc-300 text-center text-3xl font-semibold tabular-nums text-zinc-900 focus:border-zinc-900 focus:outline-none focus:ring-1 focus:ring-zinc-900"
              />
            </form>
            <.quantity_button icon="hero-plus" label="Aumentar" event="increment" target={@myself} />
          </div>
          <p
            id="item-quantity-status"
            role="status"
            class={[
              "text-center text-sm",
              if(@quantity_error, do: "text-rose-600", else: "text-zinc-500")
            ]}
          >
            {@quantity_error || "As alterações são guardadas automaticamente."}
          </p>
        </div>

        <div :if={@mode == :edit} class="flex flex-col gap-8">
          <.record_form
            :let={rf}
            id="edit-item-form"
            for={@form}
            phx-target={@myself}
            phx-change="validate"
            phx-submit="update-item"
          >
            <.item_fields rf={rf} />
          </.record_form>

          <div class="flex items-center justify-between gap-4 border-t border-zinc-200 pt-6">
            <p class="text-sm text-zinc-500">
              {if @total_quantity == 0,
                do: "O item é partilhado por todos os inventários.",
                else:
                  "Só pode ser eliminado com quantidade 0 em todos os inventários. Total atual: #{@total_quantity}."}
            </p>
            <.button
              type="button"
              variant={:danger}
              phx-click="confirm-delete-item"
              disabled={@total_quantity > 0}
              class="shrink-0"
            >
              Eliminar item
            </.button>
          </div>
        </div>
      </.modal>
    </div>
    """
  end

  attr :icon, :string, required: true
  attr :label, :string, required: true
  attr :event, :string, required: true
  attr :target, :any, required: true
  attr :disabled, :boolean, default: false

  defp quantity_button(assigns) do
    ~H"""
    <button
      type="button"
      aria-label={@label}
      title={@label}
      phx-click={JS.focus() |> JS.push(@event, target: @target)}
      disabled={@disabled}
      class="flex h-16 w-16 items-center justify-center rounded-lg bg-zinc-900 text-white hover:bg-zinc-700 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-zinc-900 focus-visible:ring-offset-2 disabled:bg-zinc-200 disabled:text-zinc-400"
    >
      <.icon name={@icon} class="h-8 w-8" />
    </button>
    """
  end

  @impl true
  def handle_event("increment", _params, socket), do: adjust(socket, 1)

  @impl true
  def handle_event("decrement", _params, socket), do: adjust(socket, -1)

  @impl true
  def handle_event("set-quantity", %{"quantity" => quantity}, socket) do
    # An empty field is someone halfway through typing.
    if String.trim(quantity) == "" do
      {:noreply, assign(socket, quantity_error: nil)}
    else
      save_quantity(socket, &Storages.set_quantity(&1, &2, quantity))
    end
  end

  @impl true
  def handle_event("edit", _params, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      item = socket.assigns.item

      {:noreply,
       assign(socket,
         mode: :edit,
         form: to_form(Products.change(item)),
         total_quantity: Products.total_quantity(item)
       )}
    end
  end

  @impl true
  def handle_event("cancel-edit", _params, socket) do
    {:noreply, assign(socket, mode: :read)}
  end

  @impl true
  def handle_event("validate", %{"product" => attrs}, socket) do
    form = socket.assigns.item |> Products.change(attrs) |> to_form(action: :validate)

    {:noreply, assign(socket, form: form)}
  end

  @impl true
  def handle_event("update-item", %{"product" => attrs}, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      case Products.update(socket.assigns.item, attrs) do
        {:ok, product} ->
          send(self(), {:item_updated, product})
          {:noreply, assign(socket, mode: :read)}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply, assign(socket, form: to_form(changeset))}
      end
    end
  end

  defp adjust(socket, delta) do
    save_quantity(socket, &Storages.adjust_quantity(&1, &2, delta))
  end

  defp save_quantity(socket, save) do
    with {:ok, socket} <- authorize(socket, [:shift, :manager, :admin]) do
      %{item: item, storage: storage} = socket.assigns

      case save.(storage.id, item.id) do
        {:ok, %{quantity: quantity}} ->
          item = %{item | quantity: quantity}
          send(self(), {:quantity_updated, item})
          {:noreply, assign(socket, item: item, quantity_error: nil)}

        {:error, %Ecto.Changeset{errors: [{_field, {message, _}} | _]}} ->
          {:noreply, assign(socket, quantity_error: "Não guardado: #{message}.")}
      end
    end
  end
end
