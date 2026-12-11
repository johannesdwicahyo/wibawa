require "spec_helper"

RSpec.describe "Wibawa map", type: :request do
  let!(:jakarta) { Store.create!(name: "Jakarta", latitude: -6.2, longitude: 106.8) }
  let!(:nowhere) { Store.create!(name: "Online") }

  after { Wibawa.config.map_tiles = { url: TEST_TILE, attribution: "Test tiles" } }

  it "hands the points and the app's tiles to the script, and lists the same places as links" do
    get "/admin/stores?view=map"
    map = response.body[/<div[^>]*data-wb-map="true"[^>]*>/]
    expect(map).to include('role="region"', 'aria-label="Map"', 'data-wb-map-tiles="data:image/gif;base64,R0lGODlhAQABAAAAACw="', 'data-wb-map-attribution="Test tiles"', "wibawa/leaflet")
    expect(CGI.unescapeHTML(map[/data-wb-map-points="([^"]*)"/, 1])).to eq(%([[-6.2,106.8,"Jakarta","/admin/stores/#{jakarta.id}"]]))
    expect(response.body).to include("Places (1)", %(href="/admin/stores/#{jakarta.id}">Jakarta</a>))
    expect(response.body).not_to include(">Online<") # no position, not on the map
    expect(response.body).to match(/<link[^>]*href="[^"]*wibawa\/leaflet[^"]*\.css"/)
  end

  it "is not offered until the app names a tile service" do
    Wibawa.config.map_tiles = nil
    get "/admin/stores"
    expect(response.body).not_to include("view=map")
    get "/admin/stores?view=map"
    expect(response.body).not_to include("data-wb-map")
    expect(response.body).to include("<table")
  end

  it "serves the map script and its stylesheet from the gem" do
    get "/admin/stores?view=map"
    script = response.body[/data-wb-map-script="([^"]+)"/, 1]
    get script
    expect(response).to have_http_status(:ok)
    expect(response.body).to start_with("/* @preserve\n * Leaflet 1.9.4")
  end
end
