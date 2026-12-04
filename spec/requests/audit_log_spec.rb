require "spec_helper"

RSpec.describe "Wibawa audit log", type: :request do
  let!(:customer) { Customer.create!(name: "Sari") }
  let!(:order) { Order.create!(number: "A-1", customer: customer) }
  let(:entries) { Wibawa::AuditEntry.order(:id) }

  def switch(on)
    Wibawa.config.audit_log = on
    Wibawa.load!
  end

  before { switch(true) }
  after do
    switch(false)
    Wibawa.config.current_user = :current_user
    Wibawa.config.mcp_authenticate_with
    Wibawa.config.mcp_write = false
  end

  it "records nothing and has no page when it is off" do
    switch(false)
    patch "/admin/orders/#{order.id}", params: { record: { number: "A-9" } }
    expect(Wibawa::AuditEntry.count).to eq(0)
    get "/admin/audit_log"
    expect(response).to have_http_status(:not_found)
  end

  it "records creates, updates with their changes, actions and deletes" do
    stub_const("AdminUser", Struct.new(:id, :name))
    admin = AdminUser.new(7, "Budi")
    Wibawa.config.current_user = -> { admin }

    post "/admin/orders", params: { record: { number: "B-2", customer_id: customer.id } }
    patch "/admin/orders/#{order.id}", params: { record: { number: "A-9" } }
    patch "/admin/orders/#{order.id}", params: { record: { number: "" } } # invalid: nothing happened
    post "/admin/orders/#{order.id}/actions/pay"
    post "/admin/orders/batch", params: { batch_action: "destroy", ids: [ order.id ] }
    delete "/admin/orders/#{Order.find_by!(number: 'B-2').id}"

    expect(entries.pluck(:action)).to eq(%w[create update pay batch_destroy destroy])
    expect(entries.pluck(:via, :actor, :actor_label).uniq).to eq([ [ "web", "AdminUser:7", "Budi" ] ])
    expect(entries.second).to have_attributes(resource_key: "orders", record_id: order.id.to_s, record_label: "A-9",
                                              data: { "number" => %w[A-1 A-9] })
    expect(entries.fourth.data).to eq("ids" => [ order.id.to_s ], "count" => 1)
  end

  it "records nothing for an action that refused, and says why" do
    2.times { post "/admin/orders/#{order.id}/actions/pay", headers: { "Referer" => "http://www.example.com/admin/orders/#{order.id}" } }

    expect(entries.pluck(:action)).to eq(%w[pay])
    expect(response).to redirect_to("/admin/orders/#{order.id}")
    expect(flash[:alert]).to eq("Already paid")
  end

  it "records nothing for a batch action or a page action that refused" do
    Wibawa.registry.fetch("orders").batch_action(:hold) { |_orders| refuse!("Not today") }
    Wibawa.registry.page("maintenance").action(:purge) { refuse!("Nothing to purge") }

    post "/admin/orders/batch", params: { batch_action: "hold", ids: [ order.id ] }
    expect(response).to redirect_to("/admin/")
    expect(flash[:alert]).to eq("Not today")

    post "/admin/pages/maintenance/purge"
    expect(flash[:alert]).to eq("Nothing to purge")
    expect(entries.count).to eq(0)

    Wibawa.config.mcp_authenticate_with { |token| :agent if token == "secret" }
    Wibawa.config.mcp_write = true
    post "/admin/mcp", headers: { "Authorization" => "Bearer secret", "Accept" => "application/json", "Content-Type" => "application/json" },
                       params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                                 params: { name: "run_batch_action", arguments: { resource: "orders", action: "hold", ids: [ order.id ] } } }.to_json
    expect(response.body).to include("Not today")
    expect(entries.count).to eq(0)
  end

  it "masks secrets and cannot be edited" do
    expect(Wibawa::AuditEntry.filter("password_digest" => %w[a b], "name" => %w[x y], "updated_at" => [ 1, 2 ]))
      .to eq("password_digest" => "[FILTERED]", "name" => %w[x y])

    entry = Wibawa::AuditEntry.record!(user: nil, action: :update, resource: Wibawa.registry["orders"], via: "web", record: order)
    expect { entry.update!(action: "nothing") }.to raise_error(ActiveRecord::ReadOnlyRecord)
    patch "/admin/audit_log/#{entry.id}", params: { record: { action: "nothing" } }
    expect(response).to have_http_status(:not_found)
  end

  it "shows the log, filtered to one record from its History button" do
    patch "/admin/orders/#{order.id}", params: { record: { number: "A-9" } }
    patch "/admin/customers/#{customer.id}", params: { record: { name: "Sari W" } }

    get "/admin/orders/#{order.id}"
    history = "/admin/audit_log?q%5Brecord_id%5D=#{order.id}&q%5Bresource_key%5D=orders"
    expect(response.body).to include(%(href="#{CGI.escapeHTML(history)}"))

    get history
    expect(response.body).to include(">A-9<")
    expect(response.body).not_to include(">Sari W<")

    get "/admin/audit_log/#{entries.first.id}"
    expect(response.body).to include("A-1", "A-9")
  end

  it "records what an agent does through the MCP server" do
    Wibawa.config.mcp_authenticate_with { |token| token == "secret" ? :agent : nil }
    Wibawa.config.mcp_write = true
    post "/admin/mcp", headers: { "Content-Type" => "application/json", "Authorization" => "Bearer secret" },
                       params: { jsonrpc: "2.0", id: 1, method: "tools/call",
                                 params: { name: "update_record", arguments: { resource: "orders", id: order.id, attributes: { number: "M-1" } } } }.to_json

    expect(entries.last).to have_attributes(action: "update", via: "mcp", actor_label: "agent", data: { "number" => %w[A-1 M-1] })
  end

  it "records what an agent reads through the MCP server, and no browser reads" do
    Wibawa.config.mcp_authenticate_with { |token| token == "secret" ? :agent : nil }
    call = lambda do |tool, arguments|
      post "/admin/mcp", headers: { "Content-Type" => "application/json", "Authorization" => "Bearer secret" },
                         params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: tool, arguments: arguments } }.to_json
    end
    order = Order.first || Order.create!(number: "R-1", customer: Customer.create!(name: "Sari"))
    before = Wibawa::AuditEntry.count

    call.("list_records", { resource: "orders", search: order.number, filters: { status: "pending" }, page: 1 })
    call.("get_record", { resource: "orders", id: order.id })
    call.("run_report", { report: "orders_by_status", params: { number: "%" } })
    call.("get_record", { resource: "orders", id: 0 }) # nothing read, nothing logged
    call.("list_resources", {})
    get "/admin/orders"
    get "/admin/orders/#{order.id}"

    entries = Wibawa::AuditEntry.order(:id).offset(before).to_a
    expect(entries.map { |e| [ e.action, e.via, e.resource_key, e.record_id ] }).to eq([
      [ "list", "mcp", "orders", nil ], [ "show", "mcp", "orders", order.id.to_s ], [ "run_report", "mcp", "orders_by_status", nil ]
    ])
    expect(entries.first.data).to include("search" => order.number, "q" => { "status" => "pending" }, "returned" => 1)
    expect(entries.last.data).to include("number" => "%", "page" => 1)
  end
end
