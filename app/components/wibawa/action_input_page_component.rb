module Wibawa
  # The page an action declared with `fields:` opens before it runs: its
  # question, the fields, and the button that runs it. For a member action
  # `record` is set; for a batch action `ids` holds the selection; for a
  # `Wibawa.page` action `page` is set and `resource` is nil.
  class ActionInputPageComponent < BaseComponent
    def initialize(action:, input:, resource: nil, record: nil, ids: nil, page: nil)
      @resource = resource
      @action = action
      @input = input
      @record = record
      @ids = ids
      @page = page
    end

    attr_reader :resource, :action, :input, :record, :ids, :page

    def batch? = !ids.nil?
    def title = action.label

    def breadcrumbs
      return [ [ page.title, helpers.page_path(page: page.key) ], [ action.label, nil ] ] if page

      crumbs = [ [ resource.label, resource.action?(:index) ? resources_path(resource: resource.key) : nil ] ]
      crumbs << [ presenter.display_name(record), resource.action?(:show) ? cancel_url : nil ] unless batch?
      crumbs << [ action.label, nil ]
    end

    # The `confirm:` text. A batch action with `confirm: true` gets the stock question.
    def question
      return action.confirm if action.confirm.is_a?(String)

      t("wibawa.confirm_batch", action: Util.lowercase(action.label)) if batch? && action.confirm
    end

    def form_url
      return helpers.page_action_path(page: page.key, page_action: action.name) if page

      batch? ? batch_resources_path(resource: resource.key) : member_action_resource_path(resource: resource.key, id: record, member_action: action.name)
    end

    def http_method = batch? || page ? :post : action.http_method

    def cancel_url
      return helpers.page_path(page: page.key) if page

      batch? || !resource.action?(:show) ? resources_path(resource: resource.key) : resource_path(resource: resource.key, id: record)
    end

    def button_style = action.destructive? ? :danger : :primary
  end
end
