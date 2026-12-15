<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/logo/wibawa-logo-white.svg">
    <img src="design/logo/wibawa-logo.svg" width="300" alt="Wibawa">
  </picture>
</h1>

A modern admin framework for Rails. One small Ruby file per model gives you scopes, filters, search, sortable tables, batch and member actions, nested forms, CSV export and authorization, in the spirit of ActiveAdmin but built on today's Rails:

- **ViewComponent** instead of Arbre. Every page is a component you can subclass and restyle.
- **Turbo**, plus one file of plain JavaScript (under 500 lines). No Stimulus, no jQuery, no build step.
- **Prebuilt Tailwind CSS** ships inside the gem. No Node, no Sass, no asset config in your app.
- **No Formtastic, no Ransack.** Filters and sort columns are an allowlist you declare, so nothing else is queryable.
- Dark mode, mobile layout, and twelve languages, Arabic laid out right to left.

*Wibawa* (wee-BAH-wah) is Indonesian/Javanese for authority and dignity. The mark is *kawung*, a batik motif once reserved for the Javanese courts, drawn as four table cells. Logo files and usage are in [`design/logo`](design/logo).

![The orders index: scopes with counts, search, filters, saved views and a table with status dots](docs/screenshots/orders.png)

| Dashboard | Report |
| --- | --- |
| ![Dashboard with four figures and the latest orders](docs/screenshots/dashboard.png) | ![A report with a two-series line chart above its table](docs/screenshots/report.png) |

| Form with nested rows, dark theme | Phone |
| --- | --- |
| ![An order form in the dark theme, with line items that can be reordered](docs/screenshots/form-dark.png) | <img src="docs/screenshots/phone.png" width="260" alt="The orders index on a phone, first column pinned"> |

## Try the demo

Open **[wibawa-demo.wokku.app/admin](https://wibawa-demo.wokku.app/admin)**: no sign-in, and its data starts over every hour. These docs are also at [wibawa-demo.wokku.app/docs](https://wibawa-demo.wokku.app/docs).

The screenshots come from the demo in [`demo/`](demo): a small batik shop with seeded customers, products and orders. It is one Rails app in one file and needs nothing but the gems in this repository.

```sh
git clone https://github.com/johannesdwicahyo/wibawa && cd wibawa
bundle install
bundle exec rake demo        # then open http://localhost:3000/admin
```

The data lives in `demo/tmp` (SQLite) and is seeded on first run; `bundle exec rake demo:reset` starts over. The demo runs in development with no sign-in. Its resource files in [`demo/wibawa/`](demo/wibawa) are a working example of everything below: scopes, filters, nested forms, batch and member actions, CSV import, reports, a custom page, saved views, the audit log, the MCP server (token `demo-token`, read-only), the board and calendar on orders, the gallery on products, and a stock-movements table paged by id.

The public demo is the same app built by the [`Dockerfile`](Dockerfile), with `WIBAWA_DEMO_HOSTED=1`. It runs in production on PostgreSQL. It has no sign-in on purpose (`authenticate_with :none`), and the shop's data is seeded again on the first request after each hour, so whatever a visitor changes lasts an hour at most. Its stock-movements table has a million rows, to show keyset paging and PostgreSQL's estimated count. The map on customers appears only when `MAP_TILES_URL` names a tile service. The same app serves this README and `docs/` as pages at `/docs` ([`demo/docs.rb`](demo/docs.rb)).

## Install

```ruby
# Gemfile
gem "wibawa"
```

```sh
bundle install
bin/rails g wibawa:install          # initializer, app/wibawa/, route, one file per model
```

Open `/admin`. Then set up who may enter in `config/initializers/wibawa.rb`:

```ruby
Wibawa.configure do |config|
  config.parent_controller = "ApplicationController"
  config.authenticate_with { redirect_to main_app.root_path unless Current.user&.admin? }
  config.current_user = -> { Current.user }   # the default is the controller method :current_user (Devise); the installer writes this line when it finds a Current model
  config.currency = "IDR"   # as: :money => "Rp 1.250.000"
end
```

The installer puts the mount line last in `config/routes.rb`. Keep it below any route of your own under the same path (a sign-in page at `/admin/login`, say): under its path the engine answers every URL. If an engine of yours adds routes after your `routes.rb` is read, the mount line is no longer last; mount from the initializer instead, which runs after them:

```ruby
Rails.application.routes.append { mount Wibawa::Engine, at: "/admin" }
```

Wibawa's pages run inside the engine, so your app's route helpers need `main_app.` there: `redirect_to main_app.login_path` in `authenticate_with`, in a `parent_controller` of your own, or in a `controller do` block. Without it the helper is looked up among Wibawa's routes and raises.

**Secure by default.** In development and test the admin is open, so `/admin` works right after the install. Everywhere else, Wibawa answers every request with 403 until `authenticate_with` is set, so a forgotten initializer cannot publish your data. If something else already guards the admin, say so instead of giving a block: `config.authenticate_with :parent_controller` (a `before_action` in your parent controller) or `config.authenticate_with :none` (a VPN, or basic auth in the proxy).

Requirements: Ruby 3.2+, Rails 7.2+, turbo-rails, and Propshaft or Sprockets. Wibawa's interface is translated into English, Indonesian (`id`), French (`fr`), German (`de`), Spanish (`es`), Italian (`it`), Brazilian Portuguese (`pt-BR`), Russian (`ru`), Japanese (`ja`), Korean (`ko`), Simplified Chinese (`zh-CN`) and Arabic (`ar`), which lays the whole admin out right to left (charts of a series still run left to right). For any of them but English, add the `rails-i18n` gem as well: it holds each language's plural rules, and Rails' own strings (date formats, validation messages) come from it.

## A resource

Each file in `app/wibawa/` registers one resource. Edits reload without a server restart.

The generators leave out columns that look secret (`digest`, `*_digest`, `*_token`, `*_secret`, `*_hash`, `*_key`, `encrypted_*` and the like) and columns the model declares with `encrypts`, and so do the default index, show page and form. This goes by name and by `encrypts` only: a secret under another name, or one key inside a JSON column, is yours to leave out. To show one anyway, name it yourself: `column :token`.

```ruby
# app/wibawa/orders.rb
Wibawa.resource Order do
  menu group: "Sales", priority: 1, icon: "receipt"

  scope :all, default: true
  scope :pending, -> { where(status: :pending) }
  scope :paid, -> { where(status: :paid) }

  search :number, "customer.name", "customer.phone"

  filter :status                      # enum => select
  filter :customer                    # belongs_to => select of customers
  filter :total, as: :number_range
  filter :created_at, as: :date_range
  filter :overdue, as: :boolean, apply: ->(value) { value == "true" ? where("due_on < ?", Date.current) : self }

  index sort: { created_at: :desc } do
    id_column
    column :number
    column :customer, sortable: "customers.name"
    column :total, as: :money
    column :status                    # enums and status columns render as colored badges
    column("Items") { |order| order.line_items.size }
    column :created_at, as: :time_ago
    actions
  end

  show do
    attributes :number, :customer, :status
    row :total, as: :money
    panel("Notes") { |order| simple_format(order.notes) }
    table_for :line_items do
      column :product
      column :quantity
      column :price, as: :money
    end
  end

  form do
    section "Order" do
      field :customer
      field :status
      field :notes, hint: "Only staff see this"
    end
    has_many :line_items, sortable: :position do
      field :product
      field :quantity
      field :price
    end
  end

  batch_action :mark_paid, confirm: true do |orders|
    orders.update_all(status: :paid)
    "#{orders.size} orders marked as paid"
  end

  member_action :refund, confirm: "Refund this order?", destructive: true do |order|
    order.refund!
    "Refund started"
  end

  controller do
    def scoped_collection = super.where(store: Current.store)
  end
end
```

Leave any block out and Wibawa infers it from the model: index columns, show rows, form fields (with the right input for enums, associations, dates, booleans, Active Storage attachments and Action Text) and strong params. A rich text field loads Action Text's editor by itself.

### Filtering on associations

```ruby
filter :customer                 # belongs_to: choose a customer
filter :tags                     # has_many / through / habtm: orders that have the chosen tag
filter "line_items.product"      # a column of an associated table: text match
filter "line_items.quantity"     # ... or a number / date range, by the column's type
filter "customer.country", as: :select
```

A filter on an associated column never duplicates rows: an order with three matching line items is listed once. Long lists of choices become a search box, as in forms.

### DSL reference

| Method | What it does |
| --- | --- |
| `menu label:, group:, priority:, icon:, if:` | Sidebar entry. `menu false` hides it. `if:` gets the current user. |
| `scope name, lambda = nil, default:, label:, count:` | Tabs above the table. Without a lambda, calls the model scope of that name. |
| `search *fields` | The search box. Dotted names (`"customer.name"`) search through an association. |
| `filter name, as:, collection:, on:, apply:` | `:string`, `:select`, `:boolean`, `:date_range`, `:number_range`, `:search` (with `on:`). Inferred when omitted. |
| `kanban field, columns:, card:, limit:` | The list as a board beside the table. See [Kanban](#kanban). |
| `calendar field` | The list on a month grid by a date or datetime column. See [Calendar](#calendar). |
| `gallery field, card:` | The list as picture cards, from an attachment or an image URL column. See [Gallery](#gallery). |
| `map latitude:, longitude:` | The list as points on a map, once `config.map_tiles` is set. See [Map](#map). |
| `index per_page:, sort:, count:, density:, paging:` | `count: false` skips `COUNT(*)` on huge tables, and `count: :estimate` shows PostgreSQL's estimate instead. `paging: :keyset` pages by id rather than OFFSET. `density: :compact` gives 32 px rows. |
| `column name, as:, label:, sortable:, link:, &block` | Formats: `:money`, `:cents` (money stored as an integer of hundredths: `total_cents` 1500000 shows as 15,000.00, under the label "Total"), `:badge`, `:boolean`, `:date`, `:datetime`, `:time_ago`, `:number`, `:percentage`, `:email`, `:url`, `:image`, `:text`, `:json`, `:tags`. |
| `actions only:, &block` | Row buttons. The block adds your own links. |
| `show { row / attributes / panel / table_for }` | Show page layout. |
| `form { field / fields / section / has_many }` | Form layout. `field name, as:, collection:, hint:, input_html:, if:`. With `if: ->(record) { record.new_record? }` a field (or a `section`, or a `has_many`) is offered only when the block says yes: otherwise it is not shown, and a value sent for it is dropped, from the form, a CSV import or MCP alike. The block gets the record as it is before the posted values reach it. Not supported on a field inside `has_many`. |
| `csv { column ... }` | Export columns (defaults to the index columns). |
| `permit_params *attrs` | Explicit strong params, if you don't want them inferred. |
| `batch_action name, label:, confirm:, &block` | Block gets the selected relation. `batch_action :destroy, false` turns off batch delete. `refuse!` and `fields:` work here too; the fields are asked once for the whole selection. |
| `member_action name, method:, confirm:, destructive:, &block` | Button on the show page. Block gets the record; return a String to flash it. Call `refuse!("why")` when the action cannot go ahead: the reason is shown as an error (to an MCP agent too) and nothing goes in the audit log. Call it before changing anything. With `fields: { notes: :text }` the button opens a page that asks for them first, and the block gets them as a second argument: see [Actions that ask for input](#actions-that-ask-for-input). |
| `actions :all, except: [...]` | Turn off CRUD actions for this resource. `:export` (the CSV download) comes with `:index` unless excepted. |
| `includes *associations` | Extra eager loading (column associations are included automatically). |
| `controller { def ... }` | Override `scoped_collection`, `find_record`, `build_record`, `record_params`, `after_save_path`, `after_destroy_path`. |

Column, panel and action blocks run in the view or controller, so `link_to`, `number_to_currency`, `redirect_to` and your own helpers all work.

### Keys, locking and databases

- **UUID keys** work throughout: links, sorting, batch selection, filters, the audit log and saved views. Searching compares a term with a key or a number column only when it could be one, so a search for "123" over a UUID column is not an error.
- **Wibawa's own tables** (`wibawa_saved_views`, `wibawa_audit_entries`, `wibawa_imports`) take the app's key type: their generators follow `config.generators { |g| g.orm :active_record, primary_key_type: :uuid }`, or `--primary-key-type=uuid`. This matters because Wibawa's models inherit from your `ApplicationRecord`: if that assigns UUIDs itself, these tables must have UUID keys too (and no default, if your tables have none).
#### Actions that ask for input

```ruby
member_action :resolve, confirm: "You checked the payer's records?",
              fields: { notes: :text, outcome: { as: :select, collection: %w[paid void], required: true } } do |ticket, input|
  ticket.resolve!(input[:outcome], note: input[:notes])
end

batch_action :hold, fields: { notes: :text } do |tickets, input|
  tickets.update_all(held_note: input[:notes])
end
```

- The button opens a page with the `confirm:` text, the fields, the button that runs the action, and Cancel. It is a plain form: it needs no JavaScript and works from the keyboard. For a batch action the page carries the selection along.
- A field is `name: :type`, or `name: { as:, label:, hint:, collection:, required: true, default: }`, with the types a form field has. `default:` is what the page opens with (`notify: { as: :boolean, default: true }` starts ticked), and what an MCP call that leaves the field out gets.
- The block gets a Hash with exactly the declared names, whatever was sent. Text is stripped, a field left empty is `nil`, and a `:boolean` field is `true` or `false`. A required field left empty brings the page back with an error.
- What was filled in is written to the audit log with the action.
- Over MCP, `list_resources` describes the fields under `action_fields`, and `run_action` and `run_batch_action` take them as `input`.
- A `Wibawa.page` action takes `fields:` too, and its block gets the Hash: `action :rebalance, fields: { note: :text } do |input| ... end`.
- Not for `method: :get` actions.

- **Optimistic locking.** For a model with a `lock_version` column, the edit form carries the version it was opened with. Saving over a change someone else made meanwhile is refused with a message, and what was typed stays in the form. Changes through the MCP server do not carry a version.
- **Soft delete.** Wibawa does nothing with `deleted_at`: it lists every row and its delete button calls `destroy`. Add `scope :active, default: true`, and leave `:destroy` out of `actions`, where that is not what you want.
- The spec suite runs on SQLite; `bundle exec rake postgres` runs the admin on PostgreSQL with UUID keys, and CI does both.

## Dashboard

```ruby
# app/wibawa/dashboard.rb
Wibawa.dashboard do
  stat("Orders today") { Order.where(created_at: Date.current.all_day).count }
  stat("Revenue this month", as: :money, link: -> { resources_path(resource: "orders", scope: "paid") }) do
    Order.paid.where(created_at: Date.current.all_month).sum(:total)
  end

  table "Latest orders", resource: :orders do
    Order.order(created_at: :desc).limit(8)
  end
end
```

Without a dashboard file, the home page lists every resource.

## Authorization

```ruby
config.authorization = :pundit          # or :action_policy
config.authorize_with { |user, action, subject| user.admin? || action.in?(%i[index show]) }
```

When your app already has policies for its own users (a customer's `UserPolicy`), give the admin its own:

```ruby
config.policy_namespace = :admin        # User => Admin::UserPolicy, Order => Admin::OrderPolicy
```

Wibawa then looks only inside the namespace and never falls back to your app's `UserPolicy`: a model with no admin policy raises, as a model with no policy does without the setting. Wibawa's own subjects follow it too (`Admin::Wibawa::ReportPolicy`, `Admin::Wibawa::PagePolicy`). With Pundit, a namespaced policy holds its own `Scope`; with ActionPolicy, its own `relation_scope`.

Actions checked: `index show new create edit update destroy export` , `batch_<name>` and each member action name. With Pundit or ActionPolicy, a missing policy method falls back sensibly (`batch_*` and member actions to `update?`, `export?` to `index?`), and the index uses your policy scope. Buttons and menu entries you can't use are hidden.

### A read-only panel

`actions :index, :show` makes one resource read-only: no new, edit or delete, no batch bar, and those URLs answer 404. To make that the rule and editing the exception:

```ruby
config.default_actions = %i[index show]     # every resource, unless it says otherwise
```

```ruby
Wibawa.resource Business do
  actions :all                              # this one may be edited
end
```

Import, batch actions and member actions exist only where a resource declares them.

### Records reached from other records

Being allowed to see an order does not make its customer visible. Where one record points at another, Wibawa asks the policy scope of the other model too:

- **Showing.** A related record outside the user's scope is shown as `#42`, not by name: in table cells, on the record's page, in CSV export and to agents over MCP. A `has_many` shown in a cell or as a table on the record's page lists only the records in scope.
- **Saving.** A form, a CSV import or an agent cannot point a record at a related record outside the user's scope: the save fails with "is not one you can choose" on that field. Only a change is judged, so a record that already points outside the user's scope can still be edited.
- **Filtering.** A filter that reaches through an association (`filter :tags`, `filter "line_items.product"`) only matches associated records in scope.

This costs one extra query per association column on a page, and nothing when a model's scope hides nothing, which is always so without `config.authorization` or with a plain `authorize_with` block (a block has no scope).

What it does not cover:

- **`scoped_collection` in a `controller do` block.** That narrows one resource's own pages. It is not consulted for records reached from another resource, so tenancy done only there is not enforced here. Put the rule in the policy scope.
- Polymorphic and `through` associations, and anything your own column blocks, panels, dashboard tables or reports load.
- A model with no policy at all is treated as having nothing to hide.

## Large associations

A `belongs_to` field or filter is a plain `<select>` while its table has up to 100 records. Above that it becomes a search box: type to find a record, pick it with the mouse or the arrow keys. A `has_many` field works the same way: a multi-select list up to 100 records, then a search box where each chosen record is a chip you can remove. Nothing to configure, and no record is out of reach because it was not among the first few hundred.

```ruby
field :customer, searchable: true    # always a search box
field :customer, searchable: false   # always a <select> (first 500 records)
```

The search uses the target model's own `search` fields when it is a Wibawa resource, and otherwise its name-like columns (`config.display_name_methods`). Results pass through your authorization scope.

## Audit log

Record every create, update, delete, member action and batch action made through the admin, whether from the browser or by an agent through the MCP server:

```sh
bin/rails g wibawa:audit_log && bin/rails db:migrate
```

```ruby
config.audit_log = true
```

Each entry holds who did it, when, the action, the record, the changed attributes (old and new value) and whether it came from the web or MCP. An agent's reads through the MCP server are recorded too (actions `list`, `show` and `run_report`). The log is an ordinary read-only resource called `audit_log`: it appears in the sidebar with search, filters and CSV, every record's page gets a **History** button, and you authorize it like any model (`Wibawa::AuditEntry`). To change its columns, register your own resource with `as: "audit_log"`.

What it does not cover:

- Changes made outside the admin (console, your app's own controllers, background jobs). Use PaperTrail or Audited for a full model history; Wibawa shows it on the record's page (below).
- Reads. Agent calls that only read are not logged.
- Changes to nested `has_many` rows are saved but only the parent's own attributes are listed.

Values of attributes matching your app's `filter_parameters`, or that Wibawa already hides from forms (`digest`, `*_digest`, `*_token`, `*_secret`, `encrypted_*` and the like), are stored as `[FILTERED]`. Rails' generated `filter_parameters` list includes `email` and `_key`, so a column or an action field named `owner_email` or `api_key` is filtered too; name an action field accordingly, or take the entry out of your list. The entry is written right after the change, not in the same transaction.

### PaperTrail and Audited

If a model uses [PaperTrail](https://github.com/paper-trail-gem/paper_trail) (`has_paper_trail`) or [Audited](https://github.com/collectiveidea/audited) (`audited`), its record page gets a **Change history** card with no setup: the 20 newest versions, each with the time, who made it, and old and new values. Only attributes the page itself shows are listed, and secret-looking ones are masked. PaperTrail shows `whodunnit` as stored (usually a user id) and needs the `object_changes` column to list values.

## Saved views

Let each user save an index page's scope, search, filters, sort and page size under a name, and come back to it from the **Views** button on the toolbar:

```sh
bin/rails g wibawa:saved_views && bin/rails db:migrate
```

```ruby
config.saved_views = true
```

A view belongs to the user who saved it (`config.current_user`). The pencil beside a view opens it for its owner to rename, delete, share or set as default:

- **Share with everyone** shows the view to every user who can open that index page. Only the owner can change or delete it.
- **Open by default** makes the index page open on that view when the user arrives from elsewhere. Clearing the filters on the page still shows the whole list. A default is personal: one per user and resource.

If the admin has no signed-in user, views are shared by everyone. A saved view is only a remembered URL, so it can never show more than the index page itself would.

## Kanban

```ruby
Wibawa.resource Order do
  kanban :status                                   # an enum: one column per value, in its order
  # kanban :stage, columns: %w[lead won lost], card: [:customer, :total], limit: 50
end
```

A **Table | Board** switch appears above the list. The board has one column per value, and its cards are in the list's order. Search, filters and the scope apply to it as they do to the table, and a saved view remembers which one was open.

- **Moving a card** is an update of that one field. It needs the update permission on that record, the field must be in the resource's form, and the audit log records it like any other change. Drag a card to another column, or use the "Move to" menu on each card, which works from the keyboard and on phones.
- **A card** shows the record's name, linked to its page, and the fields in `card:`. Without `card:`, it shows the list's first few columns.
- **A column** shows its first `limit` cards, 50 by default. When there are more, "See all in the table" opens the table narrowed to that column, if the resource has a `filter` on the field.
- Columns come from the enum, or from `columns:` for any other column.

## Calendar

```ruby
Wibawa.resource Order do
  calendar :due_on # a date or datetime column
end
```

A **Calendar** choice joins the Table | Board switch. It shows a month of whole weeks, starting on Rails' `Date.beginning_of_week`, with each record on its day. Search, filters and the scope apply as they do to the table. Previous, Today and Next move between months (`?month=2026-12`). A day shows three records and then "+N more". On a phone the grid becomes a list of the days that have something. A datetime is placed on the day it falls on in `Time.zone`.

## Gallery

```ruby
Wibawa.resource Product do
  gallery :photo                  # has_one_attached :photo, or a column holding an image URL
  # gallery :photo, card: [:price]
end
```

A **Gallery** choice joins the switch: a grid of cards, each with the record's picture, its name and the fields in `card:` (by default, the list's first two columns). The whole card opens the record. It is paged, searched and filtered like the table. A record with no picture shows a plain icon. The picture is the original upload, shown cropped to a square, so very large uploads are worth a smaller variant of your own: override the component's `image_src`.

## Map

```ruby
Wibawa.resource Store do
  map latitude: :lat, longitude: :lng
end
```

```ruby
# config/initializers/wibawa.rb: a tile service your app is allowed to use, with the credit it asks for
config.map_tiles = { url: "https://api.maptiler.com/maps/streets-v2/{z}/{x}/{y}.png?key=#{ENV['MAPTILER_KEY']}",
                     attribution: "© MapTiler © OpenStreetMap contributors", max_zoom: 19 }
```

A **Map** choice joins the switch once `config.map_tiles` is set. Until then the choice is not offered and no map is drawn, because a map shows each viewer's area to the tile service and most services need a key or an agreement. OpenStreetMap's own tile servers are not for application traffic.

- The records with both columns filled are drawn as points, up to 1,000, under the same search, filters and scope. A point's popup links to the record. Below the map, the same places are listed as links, for the keyboard and for screen readers.
- The map script is [Leaflet](https://leafletjs.com) 1.9.4 (BSD-2-Clause, its licence at `app/assets/vendor/wibawa/leaflet-LICENSE`). It ships inside the gem and loads only on a map page, so the only outside requests are to your tile URL. Allow that host for images in your Content Security Policy.

## Command palette

Press <kbd>Cmd</kbd>+<kbd>K</kbd> (<kbd>Ctrl</kbd>+<kbd>K</kbd> elsewhere) or click Search in the sidebar. The palette lists every page the user may open, a "New ..." shortcut per resource, and every report. From two characters on it also searches records in every resource that declares `search`, five hits each, through the same authorization and `scoped_collection` as the index page. There is nothing to configure.

## CSV import

```ruby
Wibawa.resource Product do
  import                          # every row creates a product
  # import key: :sku              # a row whose sku exists updates that product instead
  # import only: %i[sku name price]
end
```

This adds an **Import CSV** button to the index page, with an upload form and a template to download. The first row names the columns, by attribute name or label; by default they are the form's fields, so a CSV can set nothing the form cannot. For a `belongs_to`, use its id column (`customer_id`).

- **All or nothing.** If any row is invalid, nothing is imported and each problem is listed with its line number.
- **Check file** does a dry run: it reports the same errors, or how many records the file would create and update, with the first 20 rows and what would change in each. Nothing is kept. The check saves every row and rolls it all back, so model callbacks run (all but `after_commit`); the file is not stored, so it has to be chosen again to import it.
- **Empty cells leave the value as it is**: a new record keeps its defaults and an existing one keeps its data. An import never clears a field.
- **Authorization.** `:import` on the model (falls back to `create?`), then `create` or `update` on each row.
- The import runs inside the request and is capped at 5,000 rows. With the audit log on, each import is one entry with its counts.

### Larger files, in the background

```sh
bin/rails g wibawa:background_import && bin/rails db:migrate
```

```ruby
config.background_import = true
```

With this on, a file with more than 5,000 rows (up to 100,000) is stored and imported by an Active Job, so you need a job backend with a worker running (Solid Queue, Sidekiq, ...). The user lands on a page that waits for the result and can be left and found again from the import page. Smaller files are still imported at once. **Check file** works for large files the same way.

- The job runs as the user who started it, through the same authorization: `:import` on the model, your policy scope for looking rows up, and `create` or `update` on each row. The user must be a record Active Job can find again (any Active Record model is).
- **A resource with a `controller do ... end` block is never imported in the background**, because a `scoped_collection` or `build_record` defined there would not apply in a job. Such a resource keeps the 5,000-row limit.
- It is still all or nothing, in one transaction, and the file is parsed in memory; that is what the 100,000-row limit is for.
- The upload is kept in the `wibawa_imports` table until the job has run, then cleared. The row stays as the record of what happened.
- If the worker dies mid-import, nothing was imported (the transaction is rolled back) but the page keeps saying "Working on it"; upload the file again.
- To choose the queue: `Rails.application.config.to_prepare { Wibawa::ImportJob.queue_as :low }`.

## Custom pages

For anything that is not a model: a settings screen, a maintenance panel, a page of links. It gets a menu entry and the admin layout, and you write no controller or route.

```ruby
# app/wibawa/maintenance.rb
Wibawa.page :maintenance do
  title "Maintenance"
  menu group: "System", icon: "cog"

  view "admin/maintenance"          # app/views/admin/maintenance.html.erb

  action :clear_cache, confirm: "Clear the cache?" do
    Rails.cache.clear
    "Cache cleared"                 # shown as the flash message
  end
end
```

- **Content** is a template from your app (`view`), or a block run in the view: `content { tag.p("Jobs waiting: #{Job.pending.count}") }`.
- **Actions** become buttons in the page header. The block runs in the controller on POST, so it can `redirect_to` or `send_data` itself. `refuse!("why")` stops it with an error message and no audit entry.
- **Authorization** is `:show` on the `Wibawa::Page` object, and each action's name for its button. Pundit looks for `Wibawa::PagePolicy`.
- Pages appear in the command palette, and their actions in the audit log.

The admin's stylesheet is prebuilt, so a page's template can rely on the design tokens (`var(--wb-surface)`, `var(--wb-line)`, ...) and on classes the admin itself uses, not on arbitrary Tailwind classes. Add your own CSS with `content_for :head`.

## Reports

A report is a read-only page built from a query: a table, an optional chart and CSV export. Put it in `app/wibawa/` next to your resources:

```ruby
Wibawa.report :revenue_by_customer do
  title "Revenue by customer"
  param :from, as: :date, default: -> { 30.days.ago.to_date }
  param :status, as: :select, collection: %w[pending paid]

  sql <<~SQL
    SELECT customers.name AS customer, COUNT(*) AS orders, SUM(orders.total) AS revenue
    FROM orders JOIN customers ON customers.id = orders.customer_id
    WHERE orders.created_at >= :from AND (:status IS NULL OR orders.status = :status)
    GROUP BY customers.name ORDER BY revenue DESC
  SQL

  column :customer
  column :orders
  column :revenue, as: :money
  chart x: :customer, y: :revenue
end
```

- **Params** (`:string`, `:date`, `:number`, `:select`) become a form above the report. Their values are bound to the `:named` placeholders, never interpolated into the SQL.
- **Another database.** `sql "...", on: WarehouseRecord` runs the query on that class's connection, so a data warehouse is just another entry in `database.yml` (any database with an ActiveRecord adapter).
- **No SQL.** Give a block instead: `query { |params| Order.where(created_at: params[:from]..).group(:status).count }`. It may return a relation, a grouped hash or an array of hashes.
- **Charts.** `chart x:, y:` draws bars, for comparing categories. `chart :line, x: :month, y: :revenue` draws a line, for change over time; give it rows in time order. Hover a point for its value. Either kind takes up to six series, `y: %i[revenue refunds]`, drawn on one shared axis with a legend, so give it columns in the same unit.
- **Columns** take the same `as:` formats as index columns. Leave them out to show every column the query returns.
- **Authorization.** Reports are checked as `:show` on the `Wibawa::Report` object: `config.authorize_with { |user, action, subject| ... }` receives it as `subject`, and Pundit looks for `Wibawa::ReportPolicy#show?`.

The table is paged like an index page, and the CSV has every row, streamed in batches. A report's SQL is paged by the database (`LIMIT` and `OFFSET` are added to it), so a large result is never loaded whole; give it an `ORDER BY` so the pages stay in order. Results the database cannot page are paged in memory: a `query` block that returns a hash or an array, SQL that ends in its own `LIMIT`, and SQL Server or Oracle. The chart always draws the start of the result. Nothing stops a report's SQL from writing, so point reports at a read-only database user where you can.

## MCP server (AI agents)

Wibawa can expose your admin to AI agents over the [Model Context Protocol](https://modelcontextprotocol.io). It is off until you tell it how to recognise a token:

```ruby
# Gemfile
gem "mcp"

# config/initializers/wibawa.rb
config.mcp_authenticate_with do |token|
  ApiToken.find_by(digest: Digest::SHA256.hexdigest(token))&.user&.then { |user| user if user.admin? }
end
config.mcp_write = true   # optional; without it agents can only read
```

The endpoint is `<mount path>/mcp` (for example `/admin/mcp`). Agents send `Authorization: Bearer <token>`.

| Tool | Does | Needs `mcp_write` |
| --- | --- | --- |
| `list_resources` | Resources with their columns, scopes and filters | |
| `list_records` | A page of records; scope, search, filters, sort | |
| `get_record` | One record's detail fields | |
| `list_reports`, `run_report` | Your [reports](#reports) and their parameters; runs one and returns its rows, 1,000 per page | |
| `create_record`, `update_record`, `delete_record` | Write through the form's strong params | yes |
| `run_action` | Run a `member_action` on a record | yes |
| `run_batch_action` | Run a `batch_action` (the built-in delete included) on up to 1,000 records by id | yes |

The user your block returns goes through the same `config.authorization`, the same `scoped_collection` overrides and the same strong params as in the browser, and an agent only sees the columns a resource declares. One thing differs from the browser:

- The endpoint does not inherit from `parent_controller` (an agent has no session). In `controller do ... end` blocks, use `wibawa_current_user` rather than your app's `current_user` if the MCP server should honour them.

With the [audit log](#audit-log) on, what an agent reads is recorded as well as what it changes: one entry per `list_records` (scope, search, filters, page, rows returned), `get_record` and `run_report` call. Browser reads are not logged.

**This block is the admin gate for agents.** `authenticate_with` (your browser sign-in check) does not run here, so return a user only if they are allowed into the admin, as the example does with `user.admin?`. If you leave `config.authorization` unset, every user the block returns can read everything, and write everything when `mcp_write` is on.

Store tokens hashed and make them revocable.

### OAuth and scopes

Wibawa's MCP endpoint is an OAuth **resource server**: it checks tokens and enforces their scopes. It does not issue tokens. Those come from an authorization server you already run or add (Doorkeeper, Auth0, WorkOS, Keycloak, ...).

```ruby
config.mcp_authorization_servers = [ "https://auth.example.com" ]   # the issuer of your tokens

config.mcp_authenticate_with do |token|
  claims = MyTokens.verify(token, audience: mcp_resource)           # your check: signature, expiry, issuer, audience
  next unless claims

  user = User.find_by(id: claims["sub"])
  [ user, claims["scope"] ] if user&.admin?                         # the user, and what this token may do
end
```

**Your block must check the token's audience.** A token issued for another service must be refused, or any token your authorization server ever issued opens the admin. `mcp_resource` is this endpoint's URL, the audience to compare with. Set it: `config.mcp_resource = "https://admin.example.com/admin/mcp"`. In development and test it is worked out from the request; anywhere else Wibawa raises until it is set, because a URL taken from the request's `Host` header is one the caller chose. Wibawa cannot do this check for you: it does not know your token format.

Scopes, when the block returns them:

| Scope | Allows |
| --- | --- |
| `wibawa:read` | Read every resource and report |
| `wibawa:read:orders` | Read the `orders` resource only (a resource key or a report key) |
| `wibawa:write` | Read and change every resource |
| `wibawa:write:orders` | Read and change `orders` only |

- Write includes read. A scope with no key covers every key. Scopes with another prefix, or malformed, grant nothing; `config.mcp_scope_prefix` changes `wibawa`.
- A block that returns only a user gives an unrestricted token, as before.
- Scopes narrow, they never widen: `config.authorization` still applies inside them, and write scopes do nothing unless `config.mcp_write` is on.
- The list tools show only what the token may read, and `tools/list` leaves out the write tools for a read-only token.

With an authorization server named, the endpoint follows the MCP authorization spec for a protected server:

- `GET <mount path>/mcp/oauth-protected-resource` serves OAuth Protected Resource Metadata (RFC 9728): this endpoint's URL, your authorization servers, and the baseline scope.
- A request with no valid token gets `401` with `WWW-Authenticate: Bearer scope="wibawa:read", resource_metadata="..."`, which is how a client finds the metadata.
- A tool the token's scopes do not cover gets `403` with `error="insufficient_scope"` and the one scope that would be enough, for example `scope="wibawa:write:orders"`.

What this is not: an authorization server. There is no consent screen, client registration or token endpoint here. The metadata is served under the mount path, not at the domain's `/.well-known/`, so a client finds it through the `401` response; the spec allows either.

## Customizing the UI

- **Colors:** `config.brand_color = "#0f766e"` sets the action color (the dark-mode shade is derived from it).
- **Design tokens:** every color, both corner radii, the spacing unit and the font are CSS variables (`--wb-surface`, `--wb-rail`, `--wb-radius-card`, `--wb-spacing`, ...). Override them in a stylesheet of your own, loaded after Wibawa's: `config.stylesheets = %w[admin]`. [docs/tokens.md](docs/tokens.md) lists them all and says what is promised about them.
- **Tab icon:** the Wibawa mark by default. `config.favicon = "admin-icon.png"` uses your own asset or URL; `config.favicon = false` adds none.
- **Fonts:** Plus Jakarta Sans ships inside the gem, so the admin makes no third-party request. `config.font = :system` uses the system UI font.
- **Your own column and field types:** give a name to a format or an input, and use it with `as:` like the built-in ones:

  ```ruby
  # app/wibawa/types.rb (any file in app/wibawa, or the initializer)
  Wibawa.column_type :stars do |value, record, column|
    tag.span("★" * value.to_i + "☆" * (5 - value.to_i), role: "img", "aria-label": "#{value} of 5")
  end

  Wibawa.field_type :stars do |form, attribute, html_options|
    form.select(attribute, (1..5).map { |n| [ "★" * n, n ] }, { include_blank: true }, html_options)
  end
  ```

  ```ruby
  Wibawa.resource Review do
    index { column :rating, as: :stars }
    form  { field :rating, as: :stars }
  end
  ```

  Both blocks run in the view, so `tag`, `link_to` and your helpers work. A column type also applies on the show page, in dashboard tables and stats, and in reports; it is not called for an empty value, and CSV export and the MCP server keep giving the plain value. A field type returns only the input: Wibawa adds the label, hint and errors, and `html_options` carries the id, the classes and the error state. Text a column block returns is escaped unless it is built with `tag` or marked `html_safe`. A name Wibawa already uses (`:money`, `:select`, ...) replaces the built-in one. An input that posts an array or a hash also needs `permit_params`.
- **Markup and behaviour:** subclass any component and point Wibawa at it. `--no-template` gives a class that keeps Wibawa's template, for changing methods only; without it you also get a copy of the template to edit:

  ```sh
  bin/rails g wibawa:component index_table
  ```

  ```ruby
  config.components[:index_table] = "Admin::IndexTableComponent"
  ```

  Components: `sidebar`, `topbar`, `page_header`, `flash`, `index_page`, `scopes`, `filters`, `index_table`, `kanban`, `calendar`, `gallery`, `map`, `table`, `pagination`, `saved_views`, `show_page`, `form_page`, `field`, `nested_fields`, `combobox`, `combobox_options`, `import_page`, `import_result`, `import_status`, `action_input_page`, `dashboard`, `report_page`, `custom_page`, `error_page`, `command_palette`, `search_results`. That is every page and every part of one; only the layout file around them is not a component. [docs/components.md](docs/components.md) has a worked example for each.

## Performance

The index table is one component that loops rows and formats cells with plain methods, so a 500-row page doesn't create thousands of component objects. Associations shown in columns are eager-loaded. On very large tables, turn off scope counts (`config.scope_counts = false`). Then either skip the row count (`index count: false`) or, on PostgreSQL, show the planner's estimate (`index count: :estimate`, "1–50 of about 1,204,311"). `index paging: :keyset` makes page 10,000 as quick as page 1: it pages by "after id N" instead of OFFSET, with previous and next and no page numbers. It applies while the list is ordered by its primary key, which is the default order; sorting by another column goes back to numbered pages. The MCP server pages by offset. CSV export streams in batches of 1,000 instead of loading everything into memory.

[docs/benchmark.md](docs/benchmark.md) compares the index page with ActiveAdmin and Administrate at 50 and 500 rows: Wibawa builds it fastest and allocates the fewest objects; its HTML is the largest before compression and in the middle after.

## Testing your admin

Forms post under the key `record`, whatever the model, so a request spec reads:

```ruby
post "/admin/products", params: { record: { name: "Teh", price: 12_000 } }
patch "/admin/products/#{product.id}", params: { record: { price: 15_000 } }
```

## Coming from ActiveAdmin

| ActiveAdmin | Wibawa |
| --- | --- |
| `ActiveAdmin.register Order do` | `Wibawa.resource Order do` |
| `app/admin/orders.rb` | `app/wibawa/orders.rb` |
| `index do ... end`, `column`, `actions` | Same |
| `filter :status, as: :select` | Same, without Ransack predicates |
| `form do \|f\| f.inputs { f.input :x } end` | `form do field :x end` |
| `show do attributes_table do row :x end end` | `show do row :x end` |
| `scope :pending` | Same |
| `batch_action`, `member_action` | Same idea; the block gets the records |
| `permit_params` | Same, but optional |
| `controller do ... end` | Same |

## Development

```sh
bundle install
bundle exec rake             # style check, then unit, request and browser specs, a Sprockets boot check and the demo check
bundle exec rspec spec/requests   # skip the browser
npm install
npm run build:css            # rebuild app/assets/builds/wibawa.css after changing classes
```

The system specs (`spec/system`) drive headless Chrome, so Chrome or Chromium must be installed. The accessibility specs need `npm install` for axe-core and are skipped without it. Commit the rebuilt CSS; CI fails if it's out of date. `CONTRIBUTING.md` has the rest.

## License

MIT
