module Wibawa
  # A resource's list as a board (`kanban :status`): one column per value, its
  # cards in the list's order, with the same search, filters and scope. A card
  # moves by drag and drop, or from its "Move to" menu without a mouse.
  class KanbanComponent < BaseComponent
    def initialize(resource:, query:)
      @resource = resource
      @query = query
    end

    attr_reader :resource, :query

    def board = resource.board
    def model = resource.model
    def values = @values ||= board.values(model)

    # The first `limit` cards of a column, and whether there are more.
    # ponytail: one query per column; a board has a handful of columns.
    def cards(value)
      rows = query.relation.where(board.field => value).limit(board.limit + 1).to_a
      [ rows.first(board.limit), rows.size > board.limit ]
    end

    def heading(value) = presenter.status(value)

    # What a card shows under its title: `card:` columns, or the list's first
    # few columns without the id and the board's own field.
    def card_columns
      @card_columns ||= if board.card.any?
        board.card.map { |name| resource.index_columns.find { |column| column.name == name } || Column.new(name, {}, nil) }
      else
        resource.index_columns.reject { |column| [ :id, board.field ].include?(column.name) }.drop(1).first(3)
      end
    end

    def label(column) = column.options[:label] || model.human_attribute_name(column.name)
    def card_value(record, column) = presenter.cell(record, column)

    def movable?(record)
      resource.action?(:update) && resource.permitted_attributes.map(&:to_s).include?(board.field.to_s) &&
        wibawa_authorized?(:update, record)
    end

    def move_url(record) = helpers.move_resource_path(resource: resource.key, id: record)
    def card_url(record) = resource.action?(:show) ? resource_path(resource: resource.key, id: record) : nil

    # The table, narrowed to one column, when the board shows only the first `limit` cards.
    def more_url(value)
      filter = resource.filters.find { |f| f.name == board.field }
      return unless filter

      q = (query.filter_values || {}).merge(board.field.to_s => value)
      resources_path(resource: resource.key, **preserved_params("view", "q").symbolize_keys, q: q)
    end
  end
end
