defmodule RefoodWeb.InventoryLive do
  @moduledoc """
  The stock of a single inventory location.

  Everyone can change quantities and create items. Only managers and admins can
  edit, delete or import items, which are shared by every location.
  """
  use RefoodWeb, :live_view

  alias Refood.Inventory.Product
  alias Refood.Inventory.Products
  alias Refood.Inventory.Storages
  alias RefoodWeb.InventoryLive.ImportItems
  alias RefoodWeb.InventoryLive.ItemDetails
  alias RefoodWeb.InventoryLive.NewItem

  @impl true
  def mount(%{"storage_id" => storage_id}, _session, socket) do
    socket =
      socket
      |> assign(
        storage: Storages.get_storage!(storage_id),
        search: "",
        in_stock: false,
        selected_item: nil,
        view_to_show: nil,
        reload_on_close: false
      )
      |> stream_configure(:items, dom_id: &"item-#{&1.id}")
      |> reload()

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.live_component
      :if={@view_to_show == :new_item}
      module={NewItem}
      id="new-item"
      name={if @empty?, do: @search, else: ""}
      current_user={@current_user}
      on_cancel={JS.push("hide-view")}
    />

    <.live_component
      :if={@view_to_show == :import_items}
      module={ImportItems}
      id="import-items"
      current_user={@current_user}
      on_cancel={JS.push("hide-view")}
    />

    <.live_component
      :if={@view_to_show == :item_details}
      module={ItemDetails}
      id="item-details"
      item={@selected_item}
      storage={@storage}
      current_user={@current_user}
      on_cancel={JS.push("hide-view")}
    />

    <.confirmation_modal
      :if={@view_to_show == :confirm_delete_item}
      id="confirm-delete-item"
      type={:delete}
      question={"Eliminar \"#{Product.description(@selected_item)}\" de todos os inventários?"}
      confirm_text="Eliminar"
      deny_text="Cancelar"
      on_confirm={JS.push("delete-item", value: %{id: @selected_item.id})}
      on_cancel={JS.push("hide-view")}
    />

    <.link
      navigate={~p"/inventories"}
      class="mb-2 w-fit text-sm font-semibold leading-6 text-zinc-600 hover:text-zinc-900"
    >
      <.icon name="hero-arrow-left-solid" class="h-3 w-3" /> Inventários
    </.link>
    <.header>
      {@storage.name}
      <:actions>
        <.button phx-click="show-new-item">Criar item</.button>
      </:actions>
    </.header>

    <.table
      id="items"
      rows={@streams.items}
      row_item={fn {_dom_id, item} -> item end}
      row_click={fn {_dom_id, item} -> JS.push("show-item", value: %{id: item.id}) end}
      row_muted={&(&1.quantity == 0)}
      on_bottom={@more? && "load-more"}
    >
      <:top_controls>
        <div class="sticky top-0 z-20 flex flex-wrap items-center justify-between gap-4 bg-white p-4">
          <.table_search_input value={@search} on_change="on-filter" on_reset="on-reset-filter" />
          <div class="flex items-center gap-4">
            <.switch
              id="in-stock-filter"
              checked={@in_stock}
              label="Só com quantidade"
              phx-click="toggle-in-stock"
            />
            <div :if={@current_user.role in [:admin, :manager]} class="relative">
              <.dropdown id="items-menu">
                <:link on_click={JS.push("show-import-items")}>Importar CSV</:link>
              </.dropdown>
            </div>
          </div>
        </div>
      </:top_controls>
      <:col :let={item} label="ID">{String.slice(item.id, 0, 8)}</:col>
      <:col :let={item} label="Quantidade">
        <span class="tabular-nums">{item.quantity}</span>
      </:col>
      <:col :let={item} label="Nome" width="w-full">{Product.description(item)}</:col>
    </.table>
    <div :if={@empty?} id="items-empty" class="py-6 text-center text-sm text-zinc-500">
      Nenhum item encontrado.
    </div>
    """
  end

  @impl true
  def handle_event("hide-view", _params, socket) do
    {:noreply, hide_view(socket)}
  end

  @impl true
  def handle_event("on-filter", %{"value" => search}, socket) do
    # Keys that don't change the text, like arrows, must not reset the scroll.
    if search == socket.assigns.search do
      {:noreply, socket}
    else
      {:noreply, socket |> assign(search: search) |> reload()}
    end
  end

  @impl true
  def handle_event("on-reset-filter", _params, socket) do
    {:noreply, socket |> assign(search: "") |> reload()}
  end

  @impl true
  def handle_event("toggle-in-stock", _params, socket) do
    {:noreply, socket |> update(:in_stock, &(!&1)) |> reload()}
  end

  @impl true
  def handle_event("load-more", _params, %{assigns: %{more?: true}} = socket) do
    {items, more?} = list_items(socket, after: socket.assigns.last_item)

    {:noreply,
     socket
     |> stream(:items, items)
     |> assign(more?: more?, last_item: List.last(items) || socket.assigns.last_item)}
  end

  @impl true
  def handle_event("load-more", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("show-new-item", _params, socket) do
    {:noreply, assign(socket, view_to_show: :new_item)}
  end

  @impl true
  def handle_event("show-import-items", _params, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      {:noreply, assign(socket, view_to_show: :import_items)}
    end
  end

  @impl true
  def handle_event("show-item", %{"id" => id}, socket) do
    {:noreply, show_item(socket, id)}
  end

  @impl true
  def handle_event("confirm-delete-item", _params, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      {:noreply, assign(socket, view_to_show: :confirm_delete_item)}
    end
  end

  @impl true
  def handle_event("delete-item", %{"id" => id}, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      socket =
        case id |> Products.get!() |> Products.delete() do
          {:ok, _product} ->
            put_flash(socket, :info, "Item eliminado.")

          {:error, %Ecto.Changeset{}} ->
            put_flash(socket, :error, "Não é possível eliminar um item que ainda tem quantidade.")
        end

      {:noreply, socket |> assign(reload_on_close: true) |> hide_view()}
    end
  end

  @impl true
  def handle_info({:item_created, product}, socket) do
    # Straight to the quantity, which is what comes after creating an item.
    {:noreply,
     socket
     |> put_flash(:info, "Item criado.")
     |> assign(reload_on_close: true)
     |> show_item(product.id)}
  end

  @impl true
  def handle_info(:items_imported, socket), do: {:noreply, reload(socket)}

  @impl true
  def handle_info({:item_updated, product}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "Item guardado.")
     |> assign(reload_on_close: true)
     |> show_item(product.id)}
  end

  @impl true
  def handle_info({:quantity_updated, item}, socket) do
    socket = assign(socket, selected_item: item)

    # A pending reload means the row may be missing or out of order in the table,
    # and inserting it here would put it in the wrong place.
    if socket.assigns.reload_on_close do
      {:noreply, socket}
    else
      {:noreply, stream_insert(socket, :items, item)}
    end
  end

  defp show_item(socket, id) do
    assign(socket,
      view_to_show: :item_details,
      selected_item: Storages.get_stock!(socket.assigns.storage.id, id)
    )
  end

  defp hide_view(socket) do
    %{selected_item: item, in_stock: in_stock, reload_on_close: reload?} = socket.assigns

    socket =
      cond do
        reload? -> reload(socket)
        in_stock && item && item.quantity == 0 -> stream_delete(socket, :items, item)
        true -> socket
      end

    assign(socket, view_to_show: nil, selected_item: nil, reload_on_close: false)
  end

  defp reload(socket) do
    {items, more?} = list_items(socket)

    socket
    |> stream(:items, items, reset: true)
    |> assign(more?: more?, last_item: List.last(items), empty?: items == [])
  end

  defp list_items(socket, opts \\ []) do
    %{storage: storage, search: search, in_stock: in_stock} = socket.assigns
    Storages.list_stock(storage.id, [search: search, in_stock: in_stock] ++ opts)
  end
end
