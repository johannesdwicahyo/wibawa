module Wibawa
  class PaginationComponent < BaseComponent
    def initialize(page:, form_id:)
      @page = page
      @form_id = form_id
    end

    attr_reader :page, :form_id

    def render? = page.records.any? || page.prev?

    def page_url(params)
      helpers.url_for(preserved_params("page").merge(params))
    end

    def summary
      view = presenter.view
      total = page.total_count && view.number_with_delimiter(page.total_count)
      if page.keyset?
        t(page.estimated? ? "wibawa.pagination.total_about" : "wibawa.pagination.total", total: total) if total
      elsif page.estimated?
        t("wibawa.pagination.summary_about", from: view.number_with_delimiter(page.first_index), to: view.number_with_delimiter(page.last_index), total: total)
      elsif page.counting?
        t("wibawa.pagination.summary", from: view.number_with_delimiter(page.first_index),
                                       to: view.number_with_delimiter(page.last_index),
                                       total: view.number_with_delimiter(page.total_count))
      else
        t("wibawa.pagination.summary_uncounted", from: view.number_with_delimiter(page.first_index),
                                                 to: view.number_with_delimiter(page.last_index))
      end
    end

    def per_page_options
      (Wibawa.config.per_page_options | [ page.per_page ]).sort
    end

    def nav_class(enabled)
      class_names("inline-flex size-8 items-center justify-center rounded-control text-sm",
                  "text-ink hover:bg-surface-2" => enabled,
                  "pointer-events-none text-ink-3" => !enabled)
    end
  end
end
