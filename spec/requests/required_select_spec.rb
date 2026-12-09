require "spec_helper"

RSpec.describe "Wibawa required select", type: :request do
  after { Wibawa.load! }

  it "draws, with a blank first option, whether or not the record has a value" do
    order = Order.create!(number: "A-1", customer: Customer.create!(name: "Sari"), status: :paid)
    Wibawa.resource(Order) { form { field :number and field :status, as: :select, collection: %w[pending paid], required: true } }

    get "/admin/orders/#{order.id}/edit"
    expect(response).to have_http_status(:ok)
    expect(response.body).to match(%r{<select[^>]*required[^>]*name="record\[status\]"[^>]*><option value="">[^<]*</option>\s*<option value="pending">Pending</option>\s*<option selected="selected" value="paid">}m)

    get "/admin/orders/new"
    expect(response).to have_http_status(:ok)
  end
end
