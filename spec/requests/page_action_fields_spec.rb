require "spec_helper"

RSpec.describe "Wibawa page actions that ask for input", type: :request do
  let!(:customer) { Customer.create!(name: "Sari") }
  let!(:order) { Order.create!(number: "A-1", customer: customer) }
  let(:entries) { Wibawa::AuditEntry.order(:id) }
  let(:seen) { [] }

  before do
    Wibawa.config.audit_log = true
    log = seen
    Wibawa.registry.page("maintenance").action(:rebalance, confirm: "Move the reserve?", fields: { note: { as: :text, required: true }, notify: { as: :boolean, default: true } }) do |input|
      refuse!("Not on a Sunday") if input[:note] == "sunday"
      log << input
      "Rebalanced"
    end
  end
  after do
    Wibawa.config.audit_log = false
    Wibawa.load!
  end

  it "links its button to a page with the question and the fields" do
    get "/admin/pages/maintenance"
    expect(response.body).to match(%r{<a[^>]*href="/admin/pages/maintenance/rebalance"[^>]*>.*?Rebalance}m)
    expect(response.body).to include('action="/admin/pages/maintenance/pay_all"') # an action without fields is still a button

    get "/admin/pages/maintenance/rebalance"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Move the reserve?", 'name="input[note]"', 'name="confirmed"', 'action="/admin/pages/maintenance/rebalance"',
                                     'href="/admin/pages/maintenance">Maintenance</a>')
    expect(response.body).to match(%r{href="/admin/pages/maintenance"[^>]*>Cancel</a>})
    expect(seen).to be_empty

    get "/admin/pages/maintenance/pay_all"
    expect(response).to have_http_status(:not_found)
  end

  it "asks again for a required field, runs with the input, and records it" do
    post "/admin/pages/maintenance/rebalance", params: { confirmed: 1, input: { note: " " } }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Can&#39;t be blank")

    post "/admin/pages/maintenance/rebalance", params: { confirmed: 1, input: { note: " month end ", admin: "yes" } }
    expect(response).to redirect_to("/admin/pages/maintenance")
    expect(flash[:notice]).to eq("Rebalanced")
    expect(seen).to eq([ { note: "month end", notify: true } ])
    expect(entries.pluck(:action, :resource_key, :data)).to eq([ [ "rebalance", "pages/maintenance", { "input" => { "note" => "month end", "notify" => true } } ] ])
  end

  it "shows refuse! as an error and writes no audit entry" do
    post "/admin/pages/maintenance/rebalance", params: { confirmed: 1, input: { note: "sunday" } }
    expect(flash[:alert]).to eq("Not on a Sunday")
    expect(seen).to be_empty
    expect(entries.count).to eq(0)
  end
end
