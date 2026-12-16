module Wibawa
  # A resource's list as points on a map (`map latitude:, longitude:`), with
  # the same search, filters and scope, and the same places as a list of links
  # for the keyboard and for screen readers. The map script ships in the gem;
  # tiles come only from `config.map_tiles`.
  class MapComponent < BaseComponent
    MAX = 1000 # ponytail: points on one map; past this, filter first (or cluster, when someone needs it)

    def initialize(resource:, query:)
      @resource = resource
      @query = query
    end

    attr_reader :resource, :query

    def latitude = resource.map_options[:latitude]
    def longitude = resource.map_options[:longitude]
    def tiles = Wibawa.config.map_tiles.is_a?(Hash) ? Wibawa.config.map_tiles : { url: Wibawa.config.map_tiles.to_s }

    def records
      @records ||= query.relation.where.not(latitude => nil).where.not(longitude => nil).limit(MAX).to_a
    end

    def name(record) = (@names ||= {}.compare_by_identity)[record] ||= presenter.display_name(record) # the points and the list both show it
    def record_url(record) = show? ? (@urls ||= {}.compare_by_identity)[record] ||= presenter.record_path(resource, record) : nil

    # [[lat, lng, name, url], ...] for the script.
    def points
      records.map { |record| [ record.public_send(latitude).to_f, record.public_send(longitude).to_f, name(record).to_s, record_url(record) ] }
    end

    def map_data
      { wb_map: true, wb_map_points: points.to_json, wb_map_tiles: tiles[:url], wb_map_attribution: tiles[:attribution].to_s,
        wb_map_max_zoom: tiles[:max_zoom] || 19, wb_map_script: helpers.asset_path("wibawa/leaflet.js") }
    end

    private

    def show? = defined?(@show) ? @show : (@show = resource.action?(:show))
  end
end
