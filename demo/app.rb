# The Wibawa demo: a small batik shop admin in one file.
#
#   bundle exec rake demo          # http://localhost:3000/admin
#   bundle exec rake demo:reset    # throw the data away and seed again
#
# Locally it runs in development on SQLite, where Wibawa needs no sign-in.
# WIBAWA_DEMO_HOSTED=1 is the public demo (Dockerfile at the repository root):
# production on the DATABASE_URL it is given, open to anyone on purpose, with
# the shop's data seeded again every hour.
HOSTED = ENV["WIBAWA_DEMO_HOSTED"] == "1"
ENV["RAILS_ENV"] ||= HOSTED ? "production" : "development"
ENV["DATABASE_URL"] ||= "sqlite3:#{File.expand_path('tmp/demo.sqlite3', __dir__)}"

require "fileutils"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "propshaft"
require "mcp"
require "wibawa"
require_relative "docs"

FileUtils.mkdir_p(File.expand_path("tmp", __dir__))

module Demo
  class Application < Rails::Application
    config.root = __dir__
    config.load_defaults Rails::VERSION::STRING.to_f
    # Production settings by hand, since a one-file app has no config/environments/production.rb.
    config.enable_reloading = !HOSTED
    config.eager_load = HOSTED
    config.server_timing = true # each response reports its own time, so the hosted demo can be measured from outside
    config.secret_key_base = ENV.fetch("SECRET_KEY_BASE") { HOSTED ? raise("SECRET_KEY_BASE is not set") : "demo-only-not-a-secret" }
    config.hosts.clear
    config.consider_all_requests_local = !HOSTED
    config.assets.server = true # Propshaft serves the gem's assets itself: there is no precompile step
    config.logger = Logger.new($stdout)
    config.log_level = :info
  end
end

Wibawa.config.load_paths = [ File.expand_path("wibawa", __dir__) ]

DemoUser = Struct.new(:id, :name)
DEMO_USER = DemoUser.new(1, "Demo admin")

Wibawa.configure do |config|
  config.site_title = "Toko Kawung"
  config.current_user = -> { DEMO_USER }
  config.currency = "IDR"
  config.saved_views = true
  config.audit_log = true
  # The public demo has no sign-in on purpose; its data is seeded again every hour.
  config.authenticate_with :none if HOSTED
  # An agent can connect with: Authorization: Bearer demo-token (read-only: mcp_write stays off)
  config.mcp_authenticate_with { |token| DEMO_USER if token == "demo-token" }
  # The map view appears only with a tile service the host may use (see the README's Map section).
  config.map_tiles = { url: ENV["MAP_TILES_URL"], attribution: ENV.fetch("MAP_TILES_ATTRIBUTION", "") } if ENV["MAP_TILES_URL"]
end

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end

class Customer < ApplicationRecord
  has_many :orders, dependent: :restrict_with_error
  validates :name, presence: true
end

class Product < ApplicationRecord
  has_many :line_items, dependent: :restrict_with_error
  validates :name, :sku, presence: true
  validates :price, numericality: { greater_than: 0 }
  scope :active, -> { where(active: true) }
  scope :low_stock, -> { where(stock: ...10) }
end

class Order < ApplicationRecord
  belongs_to :customer
  has_many :line_items, -> { order(:position) }, dependent: :destroy
  accepts_nested_attributes_for :line_items, allow_destroy: true
  enum :status, { pending: 0, paid: 1, shipped: 2, cancelled: 3 }
  validates :number, presence: true, uniqueness: true
  before_save :add_up

  private

  def add_up
    items = line_items.reject(&:marked_for_destruction?)
    self.total = items.sum { |item| item.quantity.to_i * item.unit_price.to_d } if items.any?
  end
end

class LineItem < ApplicationRecord
  belongs_to :order
  belongs_to :product
  validates :quantity, numericality: { greater_than: 0 }
  before_validation { self.unit_price ||= product&.price }
end

# A year of warehouse movements: the big table, a million rows in the hosted demo.
class StockMovement < ApplicationRecord
  belongs_to :product
  enum :kind, { received: 0, sold: 1, returned: 2, adjusted: 3 }

  def display_name = "#{kind.humanize} #{quantity} × #{product.name}"
  def swatch = product.swatch # the gallery's picture: the product's
end

module Demo
  SHOP_TABLES = %w[line_items orders customers products wibawa_saved_views wibawa_audit_entries].freeze
  MOVEMENTS = HOSTED ? 1_000_000 : 20_000 # about
  MOVEMENTS_VERSION = 3 # bump to rebuild the movements on the next boot

  def self.postgres? = ActiveRecord::Base.connection.adapter_name.match?(/postg/i)

  # The shop's own rows, from demo/seeds.rb. The movements stay: they never
  # change, and they point at products 1 to 16, so ids start from 1 again.
  def self.seed_shop
    conn = ActiveRecord::Base.connection
    ActiveRecord::Base.transaction do
      if postgres?
        conn.execute("TRUNCATE #{SHOP_TABLES.join(', ')} RESTART IDENTITY")
      else
        SHOP_TABLES.each { |table| conn.delete("DELETE FROM #{table}") }
        conn.delete("DELETE FROM sqlite_sequence WHERE name IN (#{SHOP_TABLES.map { |table| conn.quote(table) }.join(', ')})")
      end
      load File.expand_path("seeds.rb", __dir__)
      ActiveRecord::Base.connection.update("UPDATE demo_state SET seeded_at = #{ActiveRecord::Base.connection.quote(Time.current)}")
    end
  end

  # The shop's cities, in demo/seeds.rb's order: Yogyakarta, Surakarta, Pekalongan,
  # Cirebon, Semarang, Jakarta, Bandung, Surabaya.
  CITIES = [ [ -7.797, 110.370 ], [ -7.575, 110.824 ], [ -6.889, 109.675 ], [ -6.732, 108.552 ],
             [ -6.966, 110.416 ], [ -6.208, 106.846 ], [ -6.917, 107.619 ], [ -7.257, 112.752 ] ].freeze

  # The big table from scratch: a database from an older demo gets it on boot.
  def self.create_movements
    conn = ActiveRecord::Base.connection
    conn.create_table :stock_movements, force: :cascade do |t| # narrow on purpose: a million rows fit a small database
      t.integer :product_id, null: false
      t.integer :kind, limit: 2, null: false
      t.integer :quantity, null: false
      t.datetime :created_at, null: false
      t.column :latitude, :real, null: false
      t.column :longitude, :real, null: false
    end
    conn.add_index :stock_movements, :created_at # the calendar reads a day at a time
    seed_movements
  end

  # One statement, so a million rows take seconds and no Ruby objects. Each
  # row number goes through a few multiply, square and wrap hashes, so kinds,
  # products, cities and days vary like a shop's, not in a visible cycle.
  def self.seed_movements
    conn = ActiveRecord::Base.connection
    products = Product.count
    generated = MOVEMENTS * 129 / 100 # about 1 in 4.5 is dropped below, for busier and quieter days
    per_day = generated / 365
    numbers = postgres? ? "SELECT generate_series(1, #{generated}) AS n" : "WITH RECURSIVE s(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM s WHERE n < #{generated}) SELECT n FROM s"
    seconds = "CAST(#{generated} - n AS BIGINT) * 86400 / #{per_day}" # the newest movement has the highest id
    created = postgres? ? "NOW() - (#{seconds}) * INTERVAL '1 second'" : "datetime('now', '-' || (#{seconds}) || ' seconds')"
    # 0..65535. Multiplying alone keeps neighbours in step (a Weyl sequence); the squaring scrambles them.
    hash = lambda do |value, prime|
      x = "((CAST(#{value} AS BIGINT) * #{prime}) % 4294967296)"
      "((#{x} * (#{x} / 65536 + 1)) % 4294967296 / 65536)"
    end
    hashes = { keep: 2654435761, kind: 2246822519, quantity: 3266489917, product: 668265263, city: 374761393,
               lat1: 2971215073, lat2: 1597334677, lng1: 3812015801, lng2: 2860486313 }
    columns = hashes.map { |name, prime| "#{hash.('n', prime)} AS #{name}" }.join(", ")
    kind = "CASE WHEN kind % 100 < 62 THEN 1 WHEN kind % 100 < 85 THEN 0 WHEN kind % 100 < 94 THEN 2 ELSE 3 END" # mostly sold
    quantity = "CASE WHEN kind % 100 BETWEEN 62 AND 84 THEN 10 + quantity % 41 ELSE 1 + quantity % 4 END" # stock arrives by the bolt
    product = "1 + ((product % 256) * (product % 256) / 256 + product % 256) * #{products} / 512" # the first few sell most
    shares = [ 25, 12, 6, 5, 10, 20, 12, 10 ] # % of movements per city, in CITIES order: Yogyakarta and Jakarta busiest
    city = ->(i) { "CASE #{CITIES.each_with_index.map { |c, k| "WHEN city % 100 < #{shares[0..k].sum} THEN #{c[i]}" }.join(' ')} END" }
    spread = ->(x, y) { "((#{x} % 256 + #{y} % 256) / 510.0 - 0.5) * 0.16" } # within about 9 km, denser in the middle
    conn.execute(<<~SQL)
      INSERT INTO stock_movements (product_id, kind, quantity, created_at, latitude, longitude)
      SELECT #{product}, #{kind}, #{quantity}, #{created}, #{city.(0)} + #{spread.('lat1', 'lat2')}, #{city.(1)} + #{spread.('lng1', 'lng2')}
      FROM (SELECT n, #{hash.("n / #{per_day}", 2654435761)} AS busy, #{columns} FROM (#{numbers}) numbers) mixed
      WHERE keep % 100 < 55 + busy % 46
    SQL
    conn.update("UPDATE demo_state SET movements = #{MOVEMENTS_VERSION}")
    conn.execute("ANALYZE stock_movements") if postgres?
  end

  # Seeds the shop again once an hour has passed, on the next request after it:
  # whatever a visitor changed lasts an hour at most.
  class HourlyReset
    def initialize(app)
      @app = app
      @lock = Mutex.new
      @checked_at = nil
    end

    def call(env)
      reset_if_due
      @app.call(env)
    end

    private

    def reset_if_due
      return if @checked_at && @checked_at > 1.minute.ago

      @lock.synchronize do
        return if @checked_at && @checked_at > 1.minute.ago

        @checked_at = Time.current
        seeded = ActiveRecord::Base.connection.select_value("SELECT seeded_at FROM demo_state")
        Demo.seed_shop if seeded.nil? || Time.zone.parse(seeded.to_s) < 1.hour.ago
      end
    end
  end
end

Demo::Application.config.middleware.use Demo::HourlyReset if HOSTED
Demo::Application.initialize!

# A database from an older demo has some of these tables; `force` starts it over.
unless ActiveRecord::Base.connection.table_exists?(:demo_state)
  ActiveRecord::Schema.verbose = false
  ActiveRecord::Schema.define do
    create_table :customers, force: :cascade do |t|
      t.string :name, null: false
      t.string :email
      t.string :city
      t.float :latitude
      t.float :longitude
      t.timestamps
    end
    create_table :products, force: :cascade do |t|
      t.string :name, null: false
      t.string :sku, null: false
      t.decimal :price, null: false
      t.integer :stock, null: false, default: 0
      t.boolean :active, null: false, default: true
      t.text :swatch # an SVG data URL, so the gallery needs no file storage
      t.timestamps
    end
    create_table :orders, force: :cascade do |t|
      t.string :number, null: false
      t.integer :status, null: false, default: 0
      t.decimal :total, null: false, default: 0
      t.references :customer, null: false
      t.text :notes
      t.timestamps
    end
    create_table :line_items, force: :cascade do |t|
      t.references :order, null: false
      t.references :product, null: false
      t.integer :quantity, null: false, default: 1
      t.decimal :unit_price
      t.integer :position
    end
    create_table :wibawa_saved_views, force: :cascade do |t| # as generated by wibawa:saved_views
      t.string :resource_key, null: false
      t.string :name, null: false
      t.text :query, null: false, default: ""
      t.string :owner
      t.boolean :shared, null: false, default: false # everyone sees it; only the owner changes it
      t.boolean :default_view, null: false, default: false # the owner's index page opens on it
      t.timestamps
    end
    create_table :wibawa_audit_entries, force: :cascade do |t| # as generated by wibawa:audit_log
      t.string :actor
      t.string :actor_label
      t.string :action, null: false
      t.string :via, null: false
      t.string :resource_key, null: false
      t.string :record_id
      t.string :record_label
      t.json :data
      t.datetime :created_at, null: false
    end
    create_table(:demo_state, force: :cascade) { |t| t.datetime :seeded_at }
  end
  ActiveRecord::Base.connection.insert("INSERT INTO demo_state (seeded_at) VALUES (NULL)")
  Demo.seed_shop
end
ActiveRecord::Base.connection.add_column(:demo_state, :movements, :integer, if_not_exists: true)
Demo.create_movements unless ActiveRecord::Base.connection.select_value("SELECT movements FROM demo_state").to_i == Demo::MOVEMENTS_VERSION

Demo::Application.routes.draw do
  mount Wibawa::Engine, at: "/admin"
  root to: redirect("/docs")
  get "/docs/files/*path", to: Docs::Controller.action(:file), format: false
  get "/docs(/:page)", to: Docs::Controller.action(:show)
  get "/up", to: ->(_env) { [ 200, { "content-type" => "text/plain" }, [ "ok" ] ] }
  get "/favicon.ico", to: ->(_env) { [ 204, {}, [] ] }
end
