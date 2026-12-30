defmodule RefoodWeb.InventoryLive.ImportItems do
  @moduledoc """
  Adds items to the catalog from a CSV file.
  """
  use RefoodWeb, :live_component

  alias Refood.Inventory.ProductImport

  @max_errors 20

  @impl true
  def mount(socket) do
    {:ok,
     socket
     |> assign(result: nil, error: nil)
     |> allow_upload(:file, accept: ~w(.csv), max_entries: 1, max_file_size: 1_000_000)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.modal show id={@id} on_cancel={@on_cancel} size={:md}>
        <:header>Importar itens</:header>
        <:footer>
          <div class="flex justify-end gap-3">
            <%= if @result do %>
              <.button type="button" phx-click={@on_cancel}>Fechar</.button>
            <% else %>
              <.button type="button" variant={:ghost} phx-click={@on_cancel}>Cancelar</.button>
              <.button
                type="submit"
                form="import-items-form"
                disabled={not ready?(@uploads.file)}
                phx-disable-with="A importar..."
              >
                Importar
              </.button>
            <% end %>
          </div>
        </:footer>

        <.summary :if={@result} result={@result} />

        <form
          :if={!@result}
          id="import-items-form"
          phx-target={@myself}
          phx-change="validate"
          phx-submit="import-items"
          class="space-y-4 text-sm text-zinc-600"
        >
          <p>
            Escolha um ficheiro CSV com as colunas <strong>nome</strong>, <strong>embalagem</strong>
            e <strong>peso</strong>. O peso leva número e unidade.
          </p>
          <pre class="overflow-x-auto rounded-lg bg-zinc-100 p-3 text-xs text-zinc-900">{example()}</pre>
          <p>Os itens que já existem não são alterados. Os novos ficam com quantidade 0.</p>

          <div>
            <label for={@uploads.file.ref} class="block font-semibold text-zinc-900">
              Ficheiro CSV
            </label>
            <.live_file_input
              upload={@uploads.file}
              class="mt-2 block w-full cursor-pointer text-sm text-zinc-600 file:mr-3 file:cursor-pointer file:rounded-lg file:border-0 file:bg-zinc-100 file:px-3 file:py-2 file:text-sm file:font-semibold file:text-zinc-900 hover:file:bg-zinc-200"
            />
            <.error :for={message <- upload_messages(@uploads.file)}>{message}</.error>
            <.error :if={@error}>{@error}</.error>
          </div>
        </form>
      </.modal>
    </div>
    """
  end

  attr :result, :map, required: true

  defp summary(assigns) do
    assigns =
      assign(assigns,
        errors: Enum.take(assigns.result.errors, @max_errors),
        hidden: max(length(assigns.result.errors) - @max_errors, 0)
      )

    ~H"""
    <div id="import-result" role="status" class="space-y-4 text-sm text-zinc-600">
      <ul class="space-y-1">
        <li class="font-semibold text-zinc-900">
          {count(@result.created, "item criado", "itens criados")}
        </li>
        <li :if={@result.existing > 0}>
          {count(@result.existing, "item já existia", "itens já existiam")}
        </li>
      </ul>
      <div :if={@errors != []}>
        <p class="font-semibold text-rose-600">
          {count(length(@result.errors), "linha não importada", "linhas não importadas")}
        </p>
        <ul id="import-errors" class="mt-1 space-y-1">
          <li :for={{line, error} <- @errors}>
            <span class="font-semibold text-zinc-900">Linha {line}:</span> {line_error(error)}
          </li>
          <li :if={@hidden > 0}>e mais {@hidden}.</li>
        </ul>
        <p class="mt-3">Corrija estas linhas e importe o mesmo ficheiro outra vez.</p>
      </div>
    </div>
    """
  end

  @impl true
  def handle_event("validate", _params, socket) do
    {:noreply, socket |> assign(error: nil) |> keep_last_file()}
  end

  @impl true
  def handle_event("import-items", _params, socket) do
    with {:ok, socket} <- authorize(socket, [:manager, :admin]) do
      results =
        consume_uploaded_entries(socket, :file, fn %{path: path}, _entry ->
          {:ok, path |> File.read!() |> ProductImport.run()}
        end)

      case results do
        [{:ok, result}] ->
          send(self(), :items_imported)
          {:noreply, assign(socket, result: result)}

        [{:error, reason}] ->
          {:noreply, assign(socket, error: file_error(reason))}

        [] ->
          {:noreply, assign(socket, error: "Escolha um ficheiro.")}
      end
    end
  end

  # Choosing another file replaces a refused one, which would otherwise stay
  # and block the import.
  defp keep_last_file(socket) do
    socket.assigns.uploads.file.entries
    |> Enum.drop(-1)
    |> Enum.reduce(socket, &cancel_upload(&2, :file, &1.ref))
  end

  defp ready?(upload) do
    upload.entries != [] and upload.errors == [] and Enum.all?(upload.entries, & &1.valid?)
  end

  defp upload_messages(upload) do
    (upload_errors(upload) ++ Enum.flat_map(upload.entries, &upload_errors(upload, &1)))
    |> Enum.uniq()
    |> Enum.map(fn
      :too_large -> "O ficheiro é demasiado grande (máximo 1 MB)."
      :not_accepted -> "O ficheiro tem de ser CSV."
      :too_many_files -> "Escolha só um ficheiro."
      _ -> "Não foi possível carregar o ficheiro. Tente outra vez."
    end)
  end

  defp file_error(:empty), do: "O ficheiro está vazio."

  defp file_error({:missing_columns, [column]}),
    do: "Falta a coluna #{column} na primeira linha."

  defp file_error({:missing_columns, columns}),
    do: "Faltam as colunas #{Enum.join(columns, ", ")} na primeira linha."

  defp line_error(:malformed),
    do: "tem colunas a mais ou aspas por fechar. Um peso com vírgula precisa de aspas: \"1,5L\"."

  defp line_error(changeset) do
    [name: "nome", packaging: "embalagem", weight: "peso"]
    |> Enum.flat_map(fn {field, label} ->
      Enum.map(translate_errors(changeset.errors, field), &"#{label} #{separator(&1)}#{&1}")
    end)
    |> Enum.join("; ")
  end

  defp separator("use " <> _), do: "inválido, "
  defp separator(_message), do: ""

  defp count(1, singular, _plural), do: "1 #{singular}"
  defp count(number, _singular, plural), do: "#{number} #{plural}"

  defp example do
    """
    nome,embalagem,peso
    Arroz agulha,saco,1KG
    Sumo de laranja,pacote,"1,5L"\
    """
  end
end
