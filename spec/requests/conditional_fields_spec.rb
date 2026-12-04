require "spec_helper"

RSpec.describe "Wibawa form fields with a condition", type: :request do
  let!(:customer) { Customer.create!(name: "Sari") }
  let!(:order) { Order.create!(number: "A-1", customer: customer, total: 7) }

  before do
    Wibawa.resource(Order) do
      form do
        field :number
        field :customer
        field :total, if: ->(order) { order.new_record? }
        section("Once saved", if: ->(order) { order.persisted? }) { field :status }
        has_many(:line_items, if: ->(order) { order.persisted? }) { field :product }
      end
      import key: :number
    end
  end
  after do
    Wibawa.config.mcp_authenticate_with
    Wibawa.config.mcp_write = false
    Wibawa.load!
  end

  it "shows a field only for the records its condition accepts" do
    get "/admin/orders/new"
    expect(response.body).to include('name="record[total]"')
    expect(response.body).not_to include("Once saved", 'name="record[status]"', "line_items_attributes")

    get "/admin/orders/#{order.id}/edit"
    expect(response.body).to include("Once saved", 'name="record[status]"', "line_items_attributes")
    expect(response.body).not_to include('name="record[total]"')
  end

  it "drops a value posted for a field that was not offered" do
    patch "/admin/orders/#{order.id}", params: { record: { number: "A-2", total: 99, status: "paid" } }
    expect(order.reload).to have_attributes(number: "A-2", total: 7, status: "paid")

    post "/admin/orders", params: { record: { number: "B-1", customer_id: customer.id, total: 9, status: "paid",
                                              line_items_attributes: { "0" => { product: "Batik" } } } }
    created = Order.find_by!(number: "B-1")
    expect(created).to have_attributes(total: 9, status: "pending")
    expect(created.line_items).to be_empty
  end

  it "holds for a CSV import and for MCP" do
    csv = "number,customer_id,total\nA-1,#{customer.id},99\nC-1,#{customer.id},5\n"
    post "/admin/orders/import", params: { file: Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: "o.csv") }
    expect(order.reload.total).to eq(7)
    expect(Order.find_by!(number: "C-1").total).to eq(5)

    Wibawa.config.mcp_authenticate_with { |token| :agent if token == "secret" }
    Wibawa.config.mcp_write = true
    post "/admin/mcp", headers: { "Authorization" => "Bearer secret", "Accept" => "application/json", "Content-Type" => "application/json" },
                       params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                                 params: { name: "update_record", arguments: { resource: "orders", id: order.id, attributes: { number: "A-3", total: 99 } } } }.to_json
    expect(order.reload).to have_attributes(number: "A-3", total: 7)
  end

  it "is refused on a field inside a has_many, and leaves a form without conditions alone" do
    expect { Wibawa.resource(Order) { form { has_many(:line_items) { field :product, if: -> { true } } } } }
      .to raise_error(Wibawa::Error, /inside has_many :line_items/)
    expect(Wibawa.registry.fetch("customers").hidden_attributes(customer)).to eq([])
  end
end
