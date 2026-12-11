module Wibawa
  # A column in an index table, show page, CSV export or dashboard table.
  Column = Struct.new(:name, :options, :block) do
    def as = options[:as]
    def link? = !!options[:link]

    # A proc label is resolved when shown, e.g. `label: -> { I18n.t("...") }`.
    def label
      value = options[:label]
      # `total_cents` shown as money is "Total", not "Total cents".
      (value.respond_to?(:call) ? value.call : value) || Util.humanize(as.to_s == "cents" ? name.to_s.delete_suffix("_cents") : name)
    end

    # Returns the SQL to sort by, or nil when the column isn't sortable.
    # `sortable: "customers.name"` sorts by an arbitrary (developer-supplied) expression.
    def sort_expression(model)
      sortable = options[:sortable]
      return nil if sortable == false
      return sortable.to_s if sortable.is_a?(String) || sortable.is_a?(Symbol)
      return name.to_s if model.respond_to?(:column_names) && model.column_names.include?(name.to_s)

      nil
    end
  end

  Filter = Struct.new(:name, :options) do
    def as = options[:as]
    # "line_items.product" reads as "Line items product".
    def label = options[:label] || Util.humanize(name.to_s.tr(".", "_"))
  end

  Scope = Struct.new(:name, :body, :options) do
    def default? = !!options[:default]
    def label = options[:label] || Util.humanize(name)

    def apply(relation)
      return relation if name == :all && body.nil?
      return relation.instance_exec(&body) if body.is_a?(Proc)
      return relation.public_send(body) if body.is_a?(Symbol)

      relation.public_send(name)
    end
  end

  # `kanban :status`: a board with one column per value of `field`.
  Kanban = Struct.new(:field, :options) do
    def limit = options[:limit] || 50
    def card = Array(options[:card]).map(&:to_sym)

    # The columns, in order: `columns:` as given, or the enum's values.
    def values(model)
      return options[:columns].map(&:to_s) if options[:columns]
      return model.defined_enums[field.to_s].keys if model.respond_to?(:defined_enums) && model.defined_enums.key?(field.to_s)

      raise Error, "kanban :#{field} needs an enum, or columns: [...]"
    end
  end

  # kind is :field, :has_many or :section. children holds nested items.
  Field = Struct.new(:kind, :name, :options, :children) do
    def as = options[:as]
    def label = options[:label] || Util.humanize(name)
  end

  # Batch, member and dashboard actions.
  Action = Struct.new(:name, :options, :block) do
    def label = options[:label] || Util.humanize(name)
    def confirm = options[:confirm]
    def http_method = (options[:method] || :post).to_sym
    def destructive? = !!options[:destructive]

    # What the action asks for before it runs: `fields: { notes: :text, reason: { as: :select, collection: [...], required: true } }`.
    def fields? = options[:fields].present?

    def fields
      (options[:fields] || {}).map { |name, opts| Field.new(:field, name.to_sym, opts.is_a?(Hash) ? opts : { as: opts }, []) }
    end
  end
end
