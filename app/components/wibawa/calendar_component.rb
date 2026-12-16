module Wibawa
  # A resource's list on a month grid (`calendar :due_on`): each record on the
  # day of that column, under the same search, filters and scope. On a phone
  # the grid becomes a list of the days that have something.
  class CalendarComponent < BaseComponent
    PER_DAY = 3 # records shown in a day's cell before "+N more"
    MAX = 1000  # past this many records in a month, two small queries per day instead of one for the month

    def initialize(resource:, query:, month: nil)
      @resource = resource
      @query = query
      @month = parse(month)
    end

    attr_reader :resource, :query, :month

    def field = resource.calendar_field
    def model = resource.model

    # Whole weeks around the month, starting on Rails' beginning of week.
    def days = @days ||= (month.beginning_of_week..month.end_of_month.end_of_week).to_a
    def weeks = days.each_slice(7).to_a
    def weekday_names = days.first(7).map { |day| I18n.t("date.abbr_day_names")[day.wday] }

    # { date => [records] } for every day shown. A month busier than MAX
    # records gets each day's first PER_DAY and a count per day instead.
    def by_day
      @by_day ||= begin
        rows = within(days.first, days.last).limit(MAX + 1).to_a
        if rows.size > MAX
          @busy = true
          days.to_h { |day| [ day, within(day, day).limit(PER_DAY).to_a ] }
        else
          rows.group_by { |record| record.public_send(field).to_date }
        end
      end
    end

    def records_on(day) = by_day.fetch(day, [])

    def count_on(day)
      by_day
      return records_on(day).size unless @busy
      (@counts ||= {})[day] ||= within(day, day).count
    end
    def in_month?(day) = day.month == month.month
    def today?(day) = day == Date.current

    def title = I18n.l(month, format: "%B %Y")
    def day_title(day) = I18n.l(day, format: :long)

    def month_url(date)
      resources_path(resource: resource.key, **preserved_params("month").symbolize_keys, month: date.strftime("%Y-%m"))
    end

    def record_url(record) = resource.action?(:show) ? resource_path(resource: resource.key, id: record) : nil
    def name(record) = presenter.display_name(record)

    private

    def within(from, to)
      range = datetime? ? from.in_time_zone.beginning_of_day..to.in_time_zone.end_of_day : from..to
      query.relation.where(field => range).reorder(field)
    end

    def datetime? = %i[datetime timestamp timestamptz].include?(model.columns_hash[field.to_s]&.type)

    def parse(value)
      Date.strptime(value.to_s, "%Y-%m").beginning_of_month
    rescue ArgumentError, TypeError
      Date.current.beginning_of_month
    end
  end
end
