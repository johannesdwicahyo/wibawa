require "spec_helper"

RSpec.describe "Wibawa actions that ask for input", type: :request do
  let!(:customer) { Customer.create!(name: "Sari") }
  let!(:order) { Order.create!(number: "A-1", customer: customer) }
  let!(:other) { Order.create!(number: "A-2", customer: customer) }
  let(:entries) { Wibawa::AuditEntry.order(:id) }
  let(:seen) { [] }

  before do
    Wibawa.config.audit_log = true
    Wibawa.load!
    log = seen
    Wibawa.registry.fetch("orders").instance_eval do
      member_action :resolve, confirm: "You checked the records?", fields: { notes: :text, reason: { as: :select, collection: %w[paid void], required: true } } do |order, input|
        log << [ order.number, input ]
        "Resolved"
      end
      batch_action :hold, confirm: true, fields: { notes: :text, urgent: :boolean } do |orders, input|
        log << [ orders.pluck(:number).sort, input ]
        "Held"
      end
    end
  end
  after do
    Wibawa.config.audit_log = false
    Wibawa.config.mcp_authenticate_with
    Wibawa.config.mcp_write = false
    Wibawa.load!
  end

  def call(name, arguments)
    post "/admin/mcp", headers: { "Authorization" => "Bearer secret", "Accept" => "application/json", "Content-Type" => "application/json" },
                       params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: name, arguments: arguments } }.to_json
    result = response.parsed_body.fetch("result")
    text = result["content"].first["text"]
    result["isError"] ? { "error" => text } : JSON.parse(text)
  end

  it "sends a member action's button to a page with the question and the fields" do
    get "/admin/orders/#{order.id}"
    expect(response.body).to match(%r{<a[^>]*href="/admin/orders/#{order.id}/actions/resolve"[^>]*>.*?Resolve}m)
    expect(response.body).not_to include("You checked the records?") # asked on the page, not in a browser dialog

    get "/admin/orders/#{order.id}/actions/resolve"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("You checked the records?", 'name="input[notes]"', 'name="input[reason]"', 'name="confirmed"',
                                     %(action="/admin/orders/#{order.id}/actions/resolve"), ">Cancel</a>")
    expect(response.body).to match(/<select[^>]*required/)
    expect(seen).to be_empty
    expect(entries.count).to eq(0)
  end

  it "runs it with only the declared fields, and records them" do
    post "/admin/orders/#{order.id}/actions/resolve", params: { confirmed: 1, input: { notes: "  called the bank ", reason: "paid", admin: "yes" } }
    expect(response).to redirect_to("/admin/orders/#{order.id}")
    expect(flash[:notice]).to eq("Resolved")
    expect(seen).to eq([ [ "A-1", { notes: "called the bank", reason: "paid" } ] ])
    expect(entries.last).to have_attributes(action: "resolve", data: { "input" => { "notes" => "called the bank", "reason" => "paid" } })
  end

  it "asks again when a required field is empty, and keeps what was typed" do
    post "/admin/orders/#{order.id}/actions/resolve", params: { confirmed: 1, input: { notes: "half done", reason: "" } }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("half done", "Can&#39;t be blank", "Fix 1 problem")
    expect(seen).to be_empty
    expect(entries.count).to eq(0)
  end

  it "asks a batch action's fields on a page that carries the selection, then runs it once for all" do
    get "/admin/orders"
    expect(response.body).not_to match(/value="hold"[^>]*data-turbo-confirm/)

    post "/admin/orders/batch", params: { batch_action: "hold", ids: [ order.id, other.id ] }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("2 selected", "Run “hold” on the selected records?", 'name="input[notes]"', 'name="batch_action"',
                                     %(name="ids[]" value="#{order.id}"), %(name="ids[]" value="#{other.id}"))
    expect(response.body).not_to include("be blank", 'role="alert"')
    expect(seen).to be_empty

    post "/admin/orders/batch", params: { batch_action: "hold", ids: [ order.id, other.id ], confirmed: 1, input: { notes: "", urgent: "1" } }
    expect(response).to have_http_status(:see_other)
    expect(seen).to eq([ [ %w[A-1 A-2], { notes: nil, urgent: true } ] ])
    expect(entries.last.data).to include("count" => 2, "input" => { "urgent" => true })
  end

  it "opens with each field's default, and uses it for a field that was not sent" do
    log = seen
    Wibawa.registry.fetch("orders").member_action(:notify, fields: { notify: { as: :boolean, default: true }, note: { as: :text, default: "Thanks" } }) do |_order, input|
      log << input and nil
    end

    get "/admin/orders/#{order.id}/actions/notify"
    expect(response.body).to match(/<input[^>]*type="checkbox"[^>]*checked="checked"[^>]*name="input\[notify\]"|<input[^>]*type="checkbox"[^>]*name="input\[notify\]"[^>]*checked="checked"/)
    expect(response.body).to match(%r{<textarea[^>]*name="input\[note\]"[^>]*>\s*Thanks</textarea>})

    post "/admin/orders/#{order.id}/actions/notify", params: { confirmed: 1, input: { notify: "0", note: "" } } # unticked and emptied on the page
    post "/admin/orders/#{order.id}/actions/notify", params: { confirmed: 1 }                                  # left out entirely
    expect(seen).to eq([ { notify: false, note: nil }, { notify: true, note: "Thanks" } ])
  end

  it "leaves an action without fields as it was" do
    post "/admin/orders/#{order.id}/actions/pay"
    expect(response).to redirect_to("/admin/orders/#{order.id}")
    expect(entries.last).to have_attributes(action: "pay", data: nil)
    get "/admin/orders/#{order.id}/actions/pay"
    expect(response).to have_http_status(:not_found)
    expect { Wibawa.registry.fetch("orders").member_action(:peek, method: :get, fields: { q: :string }) { nil } }.to raise_error(Wibawa::Error, /method: :get/)
  end

  it "takes the same fields from an MCP agent" do
    Wibawa.config.mcp_authenticate_with { |token| :agent if token == "secret" }
    Wibawa.config.mcp_write = true

    listed = call("list_resources", {}).find { |r| r["resource"] == "orders" }
    expect(listed["action_fields"]).to eq(
      "resolve" => { "notes" => { "type" => "text", "required" => false }, "reason" => { "type" => "select", "required" => true } },
      "hold" => { "notes" => { "type" => "text", "required" => false }, "urgent" => { "type" => "boolean", "required" => false } }
    )
    expect(call("run_action", resource: "orders", id: order.id, action: "resolve", input: { notes: "x" })).to eq("error" => "Reason can't be blank")
    expect(call("run_action", resource: "orders", id: order.id, action: "resolve", input: { reason: "void", extra: 1 })["message"]).to eq("Resolved")
    expect(call("run_batch_action", resource: "orders", action: "hold", ids: [ order.id ], input: { notes: "later" })).to eq("message" => "Held", "matched" => 1)
    expect(seen).to eq([ [ "A-1", { notes: nil, reason: "void" } ], [ [ "A-1" ], { notes: "later", urgent: false } ] ])
    expect(entries.where(via: "mcp").where.not(action: "list_resources").pluck(:action, :data))
      .to eq([ [ "resolve", { "input" => { "reason" => "void" } } ], [ "batch_hold", { "ids" => [ order.id ], "count" => 1, "input" => { "notes" => "later", "urgent" => false } } ] ])
  end
end
