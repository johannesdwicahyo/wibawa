require "json"

module Wibawa
  # Offset pagination. With `count: false` it skips COUNT(*) and only knows
  # whether a next page exists, which keeps huge tables fast. With
  # `count: :estimate` it asks PostgreSQL's planner for a row estimate
  # instead (other databases count exactly) and pages like `count: false`.
  class Paginator
    attr_reader :page, :per_page

    def initialize(relation, page:, per_page:, count: true)
      @relation = relation
      @page = [ page.to_i, 1 ].max
      @per_page = per_page
      @count = count
    end

    def counting? = !!@count
    def estimated? = @count == :estimate && postgres?
    def keyset? = false

    # Page numbers and the last page are only known from an exact count.
    def exact? = @count == true || (@count == :estimate && !postgres?)

    def records
      @records ||= begin
        limit = exact? ? per_page : per_page + 1
        rows = @relation.limit(limit).offset(offset).to_a
        unless exact?
          @has_next = rows.size > per_page
          rows = rows.first(per_page)
        end
        rows
      end
    end

    def offset = (page - 1) * per_page

    def total_count
      return nil unless counting?

      @total_count ||= estimated? ? estimate : unordered.count(:all)
    end

    def total_pages
      return nil unless exact?

      [ (total_count.to_f / per_page).ceil, 1 ].max
    end

    def next?
      return page < total_pages if exact?

      records
      @has_next
    end

    def prev? = page > 1
    def first_index = records.empty? ? 0 : offset + 1
    def last_index = offset + records.size

    # The query parameters of the neighbouring pages.
    def prev_params = { "page" => page - 1 }
    def next_params = { "page" => page + 1 }

    # Page numbers with :gap markers, e.g. [1, :gap, 7, 8, 9, :gap, 40].
    def window(radius: 2)
      return [] unless exact?

      last = total_pages
      pages = ([ 1, last ] + ((page - radius)..(page + radius)).to_a).select { |p| p.between?(1, last) }.uniq.sort
      pages.each_with_object([]) do |p, out|
        out << :gap if out.any? && out.last != :gap && p - out.last > 1
        out << p
      end
    end

    private

    def unordered = @relation.except(:order, :limit, :offset, :includes, :preload, :eager_load)

    def postgres? = @relation.respond_to?(:connection) && @relation.connection.adapter_name.match?(/postg/i)

    # The planner's guess from the table statistics: no scan, so it is as quick
    # on a billion rows as on ten, and as good as the last ANALYZE.
    def estimate
      plan = @relation.connection.select_value("EXPLAIN (FORMAT JSON) #{unordered.to_sql}")
      plan = JSON.parse(plan) if plan.is_a?(String)
      plan.dig(0, "Plan", "Plan Rows").to_i
    end
  end

  # Pages by "rows after this id" instead of OFFSET, so a page deep in a huge
  # table costs what the first one does. Only for a list ordered by its
  # primary key alone (Query#keyset_order); there are no page numbers.
  class KeysetPaginator < Paginator
    def initialize(relation, per_page:, key:, descending:, after: nil, before: nil, count: true)
      super(relation, page: 1, per_page: per_page, count: count)
      @key = key
      @descending = descending
      @after = after.presence
      @before = after.presence ? nil : before.presence
    end

    def keyset? = true
    def exact? = false

    def records
      @records ||= if @before
        rows = @relation.where(@descending ? @key.gt(@before) : @key.lt(@before)).reverse_order.limit(per_page + 1).to_a
        @has_prev = rows.size > per_page
        @has_next = true
        rows.first(per_page).reverse
      else
        relation = @after ? @relation.where(@descending ? @key.lt(@after) : @key.gt(@after)) : @relation
        rows = relation.limit(per_page + 1).to_a
        @has_prev = !@after.nil?
        @has_next = rows.size > per_page
        rows.first(per_page)
      end
    end

    def next? = records && @has_next
    def prev? = records && @has_prev
    def prev_params = { "before" => id_of(records.first) }
    def next_params = { "after" => id_of(records.last) }

    private

    def id_of(record) = record&.public_send(@key.name)
  end

  # Pages a Report::Result with the same interface, for PaginationComponent.
  class ReportPaginator < Paginator
    def records = @records ||= @relation.rows(limit: per_page, offset: offset)
    def total_count = @relation.total
    def exact? = true
  end
end
