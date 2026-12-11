module Wibawa
  # A resource's list as a grid of cards (`gallery :photo`): each record's
  # picture, its name and a few fields, paged like the table.
  class GalleryComponent < BaseComponent
    def initialize(resource:, records:, query:)
      @resource = resource
      @records = records
      @query = query
    end

    attr_reader :resource, :records, :query

    def field = resource.gallery_options[:field]
    def model = resource.model

    # The picture's URL: an attached image, or the column's own text. Nil for none.
    def image_src(record)
      value = record.public_send(field)
      if value.respond_to?(:attached?)
        value.attached? && value.try(:image?) ? helpers.main_app.rails_blob_path(value, only_path: true) : nil
      else
        value.presence&.to_s
      end
    end

    # `card:` columns, or the list's first two columns without the id and the picture.
    def card_columns
      @card_columns ||= if resource.gallery_options[:card].any?
        resource.gallery_options[:card].map { |name| resource.index_columns.find { |column| column.name == name } || Column.new(name, {}, nil) }
      else
        resource.index_columns.reject { |column| [ :id, field ].include?(column.name) }.drop(1).first(2)
      end
    end

    def label(column) = column.options[:label] || model.human_attribute_name(column.name)
    def card_value(record, column) = presenter.cell(record, column)
    def name(record) = presenter.display_name(record)
    def record_url(record) = resource.action?(:show) ? resource_path(resource: resource.key, id: record) : nil

    def empty_message
      key = query.filtered? ? "wibawa.empty_filtered" : "wibawa.empty"
      t(key, resource: Util.lowercase(resource.label))
    end
  end
end
