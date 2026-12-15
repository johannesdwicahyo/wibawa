require "spec_helper"
# Row links are built from one generated path per page with each record's id put in, so they must escape an id as Rails does.
RSpec.describe "Wibawa row links", type: :request do
  it "escapes each record's id in its view, edit and delete links" do
    Order.create!(number: "A-1", customer: Customer.create!(name: "Sari"))
    allow_any_instance_of(Order).to receive(:to_param).and_return("a b/é")
    get "/admin/orders"
    expect(response.body).to include(%(href="/admin/orders/a%20b%2F%C3%A9"), %(href="/admin/orders/a%20b%2F%C3%A9/edit"),
                                     %(formaction="/admin/orders/a%20b%2F%C3%A9"))
  end
end
