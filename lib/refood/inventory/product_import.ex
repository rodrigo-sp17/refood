defmodule Refood.Inventory.ProductImport do
  @moduledoc """
  Creates products from a CSV file with the columns `nome`, `embalagem` and `peso`.

  The columns may come in any order, and be separated by commas or semicolons,
  which is what Excel uses in Portuguese.
  """
  alias Refood.Inventory.Product
  alias Refood.Repo

  @columns [name: "nome", packaging: "embalagem", weight: "peso"]
  @batch_size 1000

  @type summary :: %{
          created: non_neg_integer(),
          existing: non_neg_integer(),
          errors: [{line :: pos_integer(), Ecto.Changeset.t() | :malformed}]
        }

  @doc """
  Creates the products that don't exist yet. Lines with errors are reported and
  don't stop the others, so the same file can be fixed and imported again.
  """
  @spec run(binary()) ::
          {:ok, summary()} | {:error, :empty | {:missing_columns, [String.t()]}}
  def run(content) do
    with {:ok, header, lines, separator} <- read_lines(content),
         {:ok, positions} <- find_columns(header) do
      {valid, errors} =
        lines
        |> Enum.map(fn {line, number} -> {number, parse(line, separator, header, positions)} end)
        |> Enum.split_with(&match?({_number, %Ecto.Changeset{valid?: true}}, &1))

      created = insert_all(valid)

      {:ok, %{created: created, existing: length(valid) - created, errors: errors}}
    end
  end

  defp read_lines(content) do
    lines =
      content
      |> to_utf8()
      |> String.split(["\r\n", "\n", "\r"])
      |> Enum.with_index(1)
      |> Enum.reject(fn {line, _number} -> line =~ ~r/^[\s;,]*$/ end)

    case lines do
      [] ->
        {:error, :empty}

      [{header, _number} | lines] ->
        separator = if String.contains?(header, ";"), do: ?;, else: ?,
        {:ok, header |> split(separator) |> header_names(), lines, separator}
    end
  end

  # Excel saves plain "CSV" files as Windows-1252, and "CSV UTF-8" with a BOM.
  defp to_utf8(content) do
    text =
      if String.valid?(content),
        do: content,
        else: :unicode.characters_to_binary(content, :latin1)

    text |> String.trim_leading("\uFEFF") |> String.replace("\0", "")
  end

  defp header_names({:ok, fields}),
    do: Enum.map(fields, &(&1 |> String.trim() |> String.downcase()))

  defp header_names(:error), do: []

  defp find_columns(header) do
    case for {_field, column} <- @columns, column not in header, do: column do
      [] ->
        {:ok,
         for({field, column} <- @columns, do: {field, Enum.find_index(header, &(&1 == column))})}

      missing ->
        {:error, {:missing_columns, missing}}
    end
  end

  defp parse(line, separator, header, positions) do
    with {:ok, fields} <- split(line, separator),
         # An unquoted comma, as in 1,5L, would otherwise shift or cut the values.
         true <- fields |> Enum.drop(length(header)) |> Enum.all?(&blank?/1) do
      Product.changeset(Map.new(positions, fn {field, at} -> {field, Enum.at(fields, at)} end))
    else
      _ -> :malformed
    end
  end

  # One line at a time, so that a stray quote only affects its own line.
  defp split(line, separator) do
    case Enum.to_list(CSV.decode([line], separator: separator)) do
      [ok: fields] -> {:ok, fields}
      _ -> :error
    end
  end

  defp blank?(text), do: String.trim(text) == ""

  defp insert_all(valid) do
    now = NaiveDateTime.utc_now(:second)

    entries =
      for {_number, changeset} <- valid do
        changeset
        |> Ecto.Changeset.apply_changes()
        |> Map.take([:name, :packaging, :weight])
        |> Map.merge(%{inserted_at: now, updated_at: now})
      end

    {:ok, created} =
      Repo.transaction(fn ->
        entries
        |> Enum.chunk_every(@batch_size)
        |> Enum.reduce(0, fn batch, total ->
          {count, _} = Repo.insert_all(Product, batch, on_conflict: :nothing)
          total + count
        end)
      end)

    created
  end
end
