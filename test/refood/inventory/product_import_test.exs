defmodule Refood.Inventory.ProductImportTest do
  use Refood.DataCase, async: true

  alias Refood.Inventory.Product
  alias Refood.Inventory.ProductImport

  defp descriptions, do: Product |> Repo.all() |> Enum.map(&Product.description/1) |> Enum.sort()

  test "creates new products, and leaves existing and repeated ones alone" do
    insert(:product, name: "ARROZ", packaging: "SACO", weight: "1KG")

    csv = "nome,embalagem,peso\nArroz,saco,1kg\nMel,frasco,500g\nMEL,Frasco,500 G\n"

    assert {:ok, %{created: 1, existing: 2, errors: []}} = ProductImport.run(csv)
    assert descriptions() == ["ARROZ SACO 1KG", "MEL FRASCO 500G"]
    assert {:ok, %{created: 0, existing: 3}} = ProductImport.run(csv)
  end

  test "reads files saved by Excel" do
    csv = "Peso;Nome;Embalagem;\r\n1,5L;Água;garrafa;\r\n;;;\r\n"

    assert {:ok, %{created: 1, errors: []}} = ProductImport.run("\uFEFF" <> csv)
    assert descriptions() == ["ÁGUA GARRAFA 1,5L"]

    latin1 = :unicode.characters_to_binary(csv, :utf8, :latin1)
    assert {:ok, %{created: 0, existing: 1, errors: []}} = ProductImport.run(latin1)
  end

  test "reports lines with errors by number, and imports the others" do
    csv = """
    nome,embalagem,peso

    Mel,frasco,
    Leite,pacote,1,5L
    Sumo,"pacote,1L
    Sal,pacote
    Água,garrafa,"1,5L"
    """

    assert {:ok, %{created: 1, existing: 0, errors: errors}} = ProductImport.run(csv)
    assert [{3, %Ecto.Changeset{}}, {4, :malformed}, {5, :malformed}, {6, _}] = errors
    assert descriptions() == ["ÁGUA GARRAFA 1,5L"]
  end

  test "refuses files without the columns" do
    assert {:error, :empty} = ProductImport.run("\n")
    assert {:error, {:missing_columns, ["embalagem", "peso"]}} = ProductImport.run("nome\nMel")
  end

  test "the example file is valid" do
    csv = File.read!("priv/repo/seeds/example_products.csv")
    assert {:ok, %{created: 20, existing: 0, errors: []}} = ProductImport.run(csv)
  end
end
