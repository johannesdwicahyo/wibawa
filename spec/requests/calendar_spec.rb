require "spec_helper"

RSpec.describe "Wibawa calendar", type: :request do
  include ActiveSupport::Testing::TimeHelpers
  let!(:customer) { Customer.create!(name: "Sari") }

  around { |example| travel_to(Time.zone.local(2026, 12, 10, 12)) { example.run } }

  def cell(day) = response.body[%r{<td[^>]*>\s*<p[^>]*>\s*<time datetime="#{day}">.*?</td>}m]

  it "puts each record on its day of the month, with the same search and filters" do
    a = Order.create!(number: "C-1", customer: customer, created_at: Time.zone.local(2026, 12, 3, 9))
    Order.create!(number: "C-2", customer: customer, created_at: Time.zone.local(2026, 12, 3, 23, 30))
    Order.create!(number: "C-3", customer: customer, created_at: Time.zone.local(2026, 11, 20))

    get "/admin/orders"
    expect(response.body).to include('href="/admin/orders?view=calendar"')

    get "/admin/orders?view=calendar"
    expect(response.body).to include("December 2026", %(href="/admin/orders/#{a.id}"))
    expect(cell("2026-12-03")).to include("C-1", "C-2")
    expect(response.body).not_to include(">C-3<")
    expect(cell("2026-11-30")).to be_present # whole weeks, from Monday
    expect(response.body).to include('href="/admin/orders?month=2026-11&amp;view=calendar"', 'href="/admin/orders?month=2027-01&amp;view=calendar"')

    get "/admin/orders?view=calendar&month=2026-11"
    expect(response.body).to include("November 2026", ">C-3<")
    expect(response.body).to include('<input type="hidden" name="month" value="2026-11">') # a search stays on this month

    get "/admin/orders?view=calendar&search=C-2"
    expect(cell("2026-12-03")).to include("C-2")
    expect(cell("2026-12-03")).not_to include("C-1")
  end

  it "folds a busy day into +N more, and opens on this month for a month it cannot read" do
    5.times { |n| Order.create!(number: "D-#{n}", customer: customer, created_at: Time.zone.local(2026, 12, 8, 10, n)) }
    get "/admin/orders?view=calendar&month=nonsense"
    expect(response.body).to include("December 2026")
    expect(cell("2026-12-08")).to include("+2 more")
  end

  it "shows a busy month as each day's first few and its true count" do
    stub_const("Wibawa::CalendarComponent::MAX", 4)
    5.times { |n| Order.create!(number: "E-#{n}", customer: customer, created_at: Time.zone.local(2026, 12, 2, 9, n)) }
    2.times { |n| Order.create!(number: "F-#{n}", customer: customer, created_at: Time.zone.local(2026, 12, 20, 9, n)) }

    get "/admin/orders?view=calendar"
    expect(cell("2026-12-02")).to include("E-0", "E-2", "+2 more")
    expect(cell("2026-12-02")).not_to include("E-3")
    expect(cell("2026-12-20")).to include("F-0", "F-1") # past the first MAX of the month, still shown
    expect(cell("2026-12-20")).not_to include("more")
  end
end
