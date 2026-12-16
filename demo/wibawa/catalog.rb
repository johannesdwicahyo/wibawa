Wibawa.resource Customer do
  menu group: "Sales", icon: "users", priority: 2

  search :name, :email
  filter :city, as: :select, collection: -> { Customer.distinct.order(:city).pluck(:city) }
  filter :created_at, as: :date_range

  index sort: { name: :asc } do
    column :name
    column :email, as: :email
    column :city
    column("Orders") { |customer| customer.orders.size }
    column :created_at, label: "Customer since", as: :date
    actions
  end

  form do
    field :name
    field :email
    field :city
  end

  import key: :email
  map latitude: :latitude, longitude: :longitude # shown when MAP_TILES_URL names a tile service
end

Wibawa.resource Product do
  menu group: "Catalog", icon: "tag"

  scope :all, default: true
  scope :active
  scope :low_stock

  search :name, :sku
  filter :active
  filter :price, as: :number_range
  filter :stock, as: :number_range

  index density: :compact, sort: { name: :asc } do
    column :sku
    column :name
    column :price, as: :money
    column :stock
    column :active
    actions
  end

  gallery :swatch, card: %i[price stock]

  show do
    attributes :sku, :name, :active
    row :price, as: :money
    row :stock
    row :swatch, label: "Swatch", as: :image
  end

  form do
    field :name
    field :sku
    field :price
    field :stock
    field :active
  end

  import key: :sku
end

# A year of warehouse movements: a million rows in the hosted demo, to show
# paging by id (no OFFSET), PostgreSQL's estimated count, and every view
# reading only what it shows.
Wibawa.resource StockMovement do
  menu group: "Catalog", icon: "box", label: "Stock movements"
  actions :index, :show, except: [ :export ] # a million rows: no CSV download on the public demo

  filter :kind
  filter :product

  index paging: :keyset, count: :estimate do
    column :id
    column :product
    column :kind
    column :quantity
    column :created_at, label: "When"
  end

  kanban :kind, card: %i[product quantity]
  calendar :created_at
  gallery :swatch, card: %i[kind created_at]
  map latitude: :latitude, longitude: :longitude # shown when MAP_TILES_URL names a tile service
end
