require "spec_helper"

RSpec.describe "Wibawa gallery", type: :request do
  after { Wibawa.load! }

  it "shows each record's picture and name as a card, paged like the table" do
    with = Product.create!(name: "Kopi")
    with.photo.attach(io: StringIO.new(Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")), filename: "kopi.png", content_type: "image/png")
    Product.create!(name: "Teh")

    get "/admin/products"
    expect(response.body).to include('href="/admin/products?view=gallery"')

    get "/admin/products?view=gallery"
    cards = response.body[%r{<ul[^>]*data-wb-gallery.*?</ul>}m]
    expect(cards).to include(">Kopi</a>", ">Teh</a>", %(href="/admin/products/#{with.id}"))
    expect(cards.scan("<img").size).to eq(1) # Teh has no photo: an icon
    expect(cards).to match(%r{<img[^>]*src="/rails/active_storage/blobs/[^"]+/kopi\.png"})
    expect(response.body).to include('aria-label="Pagination"')

    Product.destroy_all
    get "/admin/products?view=gallery"
    expect(response.body).to include("No products yet.")
  end

  it "takes a column that holds an image URL" do
    Wibawa.registry.fetch("orders").gallery(:number, card: [ :total ])
    Order.create!(number: "https://example.com/a.png", customer: Customer.create!(name: "Sari"), total: 7)
    get "/admin/orders?view=gallery"
    expect(response.body).to include('src="https://example.com/a.png"', "Total")
  end
end
