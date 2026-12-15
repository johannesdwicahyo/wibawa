require "spec_helper"

RSpec.describe "Wibawa kanban", type: :request do
  let!(:customer) { Customer.create!(name: "Sari") }
  let!(:first) { Order.create!(number: "A-1", customer: customer, total: 12) }
  let!(:second) { Order.create!(number: "A-2", customer: customer, status: :paid) }

  after do
    Wibawa.config.audit_log = false
    Wibawa.load!
  end

  def column(value) = response.body[%r{<section[^>]*data-wb-column="#{value}".*?</section>}m]

  it "shows the list as a board, one column per enum value, with the same search, filters and scope" do
    get "/admin/orders"
    expect(response.body).to include('href="/admin/orders?view=kanban"', 'aria-current="page"') # the switcher; the table is current
    expect(response.body).not_to include("data-wb-board")

    get "/admin/orders?view=kanban"
    expect(column("pending")).to include("A-1", "Customer", "Sari", "Total", 'data-wb-card', %(action="/admin/orders/#{first.id}/move"))
    expect(column("paid")).to include("A-2")
    expect(column("paid")).not_to include("A-1")
    expect(response.body).to include('<input type="hidden" name="view" value="kanban">') # search and filters stay on the board
    expect(response.body).not_to include('aria-label="Pagination"')

    get "/admin/orders?view=kanban&search=A-2"
    expect(column("pending")).not_to include("A-1")
    expect(response.body).to include('href="/admin/orders?search=A-2"') # back to the table, same search

    get "/admin/orders?view=nope"
    expect(response.body).to include("<table") # an unknown view is the table
  end

  it "gives every card's move form the page's token, which the move accepts" do
    ActionController::Base.allow_forgery_protection = true
    get "/admin/orders?view=kanban"
    forms = column("pending").scan(%r{<form[^>]*action="/admin/orders/#{first.id}/move".*?</form>}m)
    expect(forms.size).to eq(1)
    expect(forms.first).not_to include('id="value"') # one select per card: no repeated id
    token = forms.first[/name="authenticity_token" value="([^"]+)"/, 1]
    patch "/admin/orders/#{first.id}/move", params: { value: "paid", authenticity_token: token }
    expect(response).to have_http_status(:redirect)
    expect(first.reload).to be_paid
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  it "moves a card with an update of that one field, logged, and back to the board" do
    Wibawa.config.audit_log = true
    patch "/admin/orders/#{first.id}/move", params: { value: "paid" }, headers: { "Referer" => "http://www.example.com/admin/orders?view=kanban" }
    expect(response).to redirect_to("/admin/orders?view=kanban")
    expect(first.reload).to be_paid
    expect(Wibawa::AuditEntry.last).to have_attributes(action: "update", data: include("status" => %w[pending paid]))

    patch "/admin/orders/#{first.id}/move", params: { value: "lost" }
    expect(response).to have_http_status(:not_found)
  end

  it "moves only what the user may update, and only a field the form offers" do
    Wibawa.config.authorize_with { |_user, action, subject| !(action == :update && subject == first) }
    get "/admin/orders?view=kanban"
    expect(column("pending")).not_to include("data-wb-card")
    patch "/admin/orders/#{first.id}/move", params: { value: "paid" }
    expect(flash[:alert]).to eq("You don't have permission to do that.")
    expect(first.reload).to be_pending

    Wibawa.config.authorization = nil
    Wibawa.registry.fetch("orders").form { field :number }
    patch "/admin/orders/#{first.id}/move", params: { value: "paid" }
    expect(response).to have_http_status(:not_found)
  end

  it "shows the first cards of a long column, with the rest one click away in the table" do
    Wibawa.registry.fetch("orders").kanban(:status, limit: 1)
    Order.create!(number: "A-3", customer: customer)
    get "/admin/orders?view=kanban"
    expect(column("pending")).to include("1+", "A-3")
    expect(column("pending")).not_to include("A-1")
    expect(column("pending")).to include('href="/admin/orders?q%5Bstatus%5D=pending"')
  end

  it "needs an enum or columns:" do
    Wibawa.registry.fetch("orders").kanban(:number)
    expect { get "/admin/orders?view=kanban" }.to raise_error(ActionView::Template::Error, /needs an enum, or columns/)
  end
end
