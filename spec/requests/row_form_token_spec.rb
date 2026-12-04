require "spec_helper"
# A page drawn twice in the test app is the same text twice. Specs say `not_to include("X-9")` of whole pages,
# and a random token on the page can contain any three characters once in a few thousand pages.
RSpec.describe "Wibawa row form token", type: :request do
  it "has no random text on a page when forgery protection is off, and a token when it is on" do
    Order.create!(number: "A-1", customer: Customer.create!(name: "Sari"))
    a, b = 2.times.map { get "/admin/orders"; response.body }
    expect(a).to eq(b)
    expect(a).not_to include("authenticity_token")
    ActionController::Base.allow_forgery_protection = true
    get "/admin/orders"
    expect(response.body).to match(/<form id="wb-row-form"[^>]*><input type="hidden" name="authenticity_token" value="[\w-]{40,}"/)
  ensure
    ActionController::Base.allow_forgery_protection = false
  end
end
