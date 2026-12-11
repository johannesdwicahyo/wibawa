require "spec_helper"
require "pundit"
require "action_policy"

# An app whose own policies are written for its customers: the admin gets
# policies of its own under Admin::, and the app's never decide anything there.
RSpec.describe "Wibawa with a policy namespace", type: :request do
  let!(:customer) { Customer.create!(name: "Sari") }
  let!(:open_order) { Order.create!(number: "A-1", customer: customer) }
  let!(:secret_order) { Order.create!(number: "X-9", customer: customer) }
  let(:models) { %w[Customer Order LineItem Product Store Wibawa::Report Wibawa::Page] }

  before { Wibawa.config.policy_namespace = :admin }
  after do
    Wibawa.config.policy_namespace = nil
    Wibawa.config.authorization = nil
  end

  shared_examples "namespaced policies" do
    it "uses the admin's policies and scope, and never the app's" do
      get "/admin/orders"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("A-1")
      expect(response.body).not_to include("X-9") # Admin::OrderPolicy's scope, not the app's (which shows nothing)
      get "/admin/orders/#{secret_order.id}"
      expect(response).to have_http_status(:not_found)
    end

    it "does not fall back to the app's policy for a model the admin has none for" do
      authorizer = Wibawa::Authorization.build(nil)
      expect(authorizer.authorized?(:index, Order)).to be(true)
      hide_const("Admin::CustomerPolicy")
      expect { authorizer.authorized?(:index, Customer) }.to raise_error(missing_policy)
    end
  end

  describe "Pundit" do
    let(:missing_policy) { Pundit::NotDefinedError }

    before do
      app_policy = Class.new do
        attr_reader :user, :record

        def initialize(user, record) = (@user, @record = user, record)
        %i[index? show? create? update? destroy?].each { |rule| define_method(rule) { false } }
      end
      admin_policy = Class.new(app_policy) { %i[index? show? create? update? destroy?].each { |rule| define_method(rule) { true } } }
      scope = Class.new do
        def initialize(_user, scope) = (@scope = scope)
        def resolve = @scope.all
      end
      stub_const("Admin", Module.new)
      models.each do |name|
        stub_const("#{name}Policy", Class.new(app_policy))
        stub_const("#{name}Policy::Scope", Class.new(scope) { def resolve = @scope.none })
        stub_const("Admin::#{name}Policy", Class.new(admin_policy))
        stub_const("Admin::#{name}Policy::Scope", Class.new(scope))
      end
      stub_const("Admin::OrderPolicy::Scope", Class.new(scope) { def resolve = @scope.where.not(number: "X-9") })
      Wibawa.config.authorization = :pundit
    end

    it_behaves_like "namespaced policies"
  end

  describe "ActionPolicy" do
    let(:missing_policy) { ActionPolicy::NotFound }

    before do
      ActionPolicy::LookupChain.namespace_cache_enabled = false # classes are made anew for every example
      app_policy = Class.new(ActionPolicy::Base) do
        authorize :user, allow_nil: true
        %i[index? show? create? update? destroy?].each { |rule| define_method(rule) { false } }
        scope_for(:active_record_relation) { |relation| relation.none }
      end
      admin_policy = Class.new(ActionPolicy::Base) do
        authorize :user, allow_nil: true
        %i[index? show? create? update? destroy?].each { |rule| define_method(rule) { true } }
        scope_for(:active_record_relation) { |relation| relation }
      end
      stub_const("Admin", Module.new)
      stub_const("Wibawa::ReportPolicy", Class.new(app_policy))
      stub_const("Wibawa::PagePolicy", Class.new(app_policy))
      (models - %w[Wibawa::Report Wibawa::Page]).each { |name| stub_const("#{name}Policy", Class.new(app_policy)) }
      stub_const("Admin::Wibawa", Module.new)
      models.each { |name| stub_const("Admin::#{name}Policy", Class.new(admin_policy)) }
      stub_const("Admin::OrderPolicy", Class.new(admin_policy) { scope_for(:active_record_relation) { |relation| relation.where.not(number: "X-9") } })
      Wibawa.config.authorization = :action_policy
    end

    it_behaves_like "namespaced policies"
  end
end
