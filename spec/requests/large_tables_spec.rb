require "spec_helper"

RSpec.describe "Wibawa on large tables", type: :request do
  let!(:customer) { Customer.create!(name: "Sari") }
  let!(:orders) { (1..5).map { |n| Order.create!(number: "K-#{n}", customer: customer) } }

  after { Wibawa.load! }

  def numbers = response.body.scan(/>(K-\d)</).flatten
  def link(rel) = response.body[/<a[^>]*href="([^"]*)"[^>]*rel="#{rel}"|<a[^>]*rel="#{rel}"[^>]*href="([^"]*)"/] && CGI.unescapeHTML(Regexp.last_match(1) || Regexp.last_match(2))

  it "pages by id instead of OFFSET while the list is ordered by id, both ways" do
    Wibawa.registry.fetch("orders").index(per_page: 2, paging: :keyset)

    get "/admin/orders"
    expect(numbers).to eq(%w[K-5 K-4])
    expect(response.body).to include("5 in all").and include('aria-disabled="true"') # no previous page
    expect(link("next")).to eq("/admin/orders?after=#{orders[3].id}")

    get link("next")
    expect(numbers).to eq(%w[K-3 K-2])
    get link("next")
    expect(numbers).to eq(%w[K-1])
    expect(link("next")).to be_nil

    get link("prev")
    expect(numbers).to eq(%w[K-3 K-2])
    get link("prev")
    expect(numbers).to eq(%w[K-5 K-4])
    expect(link("prev")).to be_nil

    get "/admin/orders?after=#{orders[3].id}&sort=number&direction=asc" # another order: numbered pages, the position dropped
    expect(numbers).to eq(%w[K-1 K-2])
    expect(response.body).to include('href="/admin/orders?direction=asc&amp;page=2&amp;sort=number"')
  end

  it "keeps the filters and search, and starts again when they change" do
    Wibawa.registry.fetch("orders").index(per_page: 2, paging: :keyset, count: false)
    get "/admin/orders", params: { search: "K-", after: orders[4].id }
    expect(numbers).to eq(%w[K-4 K-3])
    expect(link("next")).to eq("/admin/orders?after=#{orders[2].id}&search=K-")
    expect(response.body).not_to include("in all")
    expect(response.body).to include('href="/admin/orders?scope=all&amp;search=K-"') # a scope tab starts from the top
  end

  it "counts exactly where there is no estimate to ask for (SQLite), and pages like count: false" do
    Wibawa.registry.fetch("orders").index(per_page: 2, count: :estimate)
    get "/admin/orders"
    expect(response.body).to include("1–2 of 5")
    expect(response.body).to include('href="/admin/orders?page=2"')
  end

  it "estimates on PostgreSQL from the planner, with no page numbers" do
    page = Wibawa::Paginator.new(Order.order(:id), page: 1, per_page: 2, count: :estimate)
    allow(page).to receive(:postgres?).and_return(true)
    allow(Order.connection).to receive(:select_value).with(/\AEXPLAIN \(FORMAT JSON\) SELECT/).and_return('[{"Plan": {"Plan Rows": 1234567}}]')
    expect([ page.total_count, page.estimated?, page.window, page.next? ]).to eq([ 1_234_567, true, [], true ])
  end

  it "refuses an option it does not know" do
    expect { Wibawa.registry.fetch("orders").index(paging: :cursor) }.to raise_error(Wibawa::Error, /paging/)
    expect { Wibawa.registry.fetch("orders").index(count: :roughly) }.to raise_error(Wibawa::Error, /count/)
  end
end
