# Example inventory items. Safe to run more than once: items that already exist
# are left alone, along with their quantities.
#
#     mix run priv/repo/seeds/inventory.exs

alias Refood.Inventory.Products
alias Refood.Inventory.Storages

storages =
  case Storages.list_storages() do
    [] ->
      {:ok, storage} = Storages.create(%{name: "Armazém"})
      [storage]

    storages ->
      storages
  end

# Name, packaging, weight, and the quantity in the first storage. The other
# storages start empty.
items = [
  {"Arroz agulha", "saco", "1KG", 24},
  {"Arroz carolino", "saco", "5KG", 6},
  {"Atum em óleo", "lata", "120G", 48},
  {"Açúcar branco", "pacote", "1KG", 15},
  {"Azeite virgem extra", "garrafa", "750ML", 8},
  {"Bolacha Maria", "pacote", "200G", 32},
  {"Café moído", "pacote", "250G", 0},
  {"Coca-Cola", "garrafa", "1L", 12},
  {"Coca-Cola", "lata", "330ML", 36},
  {"Esparguete", "pacote", "500G", 40},
  {"Farinha de trigo", "pacote", "1KG", 0},
  {"Feijão preto", "lata", "820G", 18},
  {"Grão-de-bico", "frasco", "540G", 21},
  {"Iogurte natural", "copo", "125G", 0},
  {"Leite meio-gordo", "pacote", "1L", 60},
  {"Molho de tomate", "lata", "500G", 14},
  {"Óleo alimentar", "garrafa", "1L", 9},
  {"Queijo flamengo", "embalagem", "400G", 0},
  {"Sal fino", "pacote", "1KG", 5},
  {"Sumo de laranja", "pacote", "1L", 11}
]

created =
  Enum.count(items, fn {name, packaging, weight, quantity} ->
    case Products.register(%{name: name, packaging: packaging, weight: weight}) do
      {:ok, product} ->
        {:ok, _} = Storages.set_quantity(hd(storages).id, product.id, quantity)
        true

      {:error, %{errors: [name: {"este item já existe", _}]}} ->
        false
    end
  end)

IO.puts("Created #{created} inventory items in #{hd(storages).name}.")
