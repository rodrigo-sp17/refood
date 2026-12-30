defmodule Refood.Repo.Migrations.AddPackagingAndWeightToProducts do
  use Ecto.Migration

  def up do
    alter table(:products) do
      add :packaging, :text, null: false, default: ""
      add :weight, :text, null: false, default: ""
    end

    drop unique_index(:products, [:name], name: "products_name_index")

    create unique_index(:products, [:name, :packaging, "lower(weight)"],
             name: "products_description_index"
           )
  end

  def down do
    drop index(:products, [:name], name: "products_description_index")
    create unique_index(:products, [:name], name: "products_name_index")

    alter table(:products) do
      remove :packaging
      remove :weight
    end
  end
end
