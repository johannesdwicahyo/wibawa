require "kramdown"
require "kramdown-parser-gfm"
require "rouge"
require "nokogiri"

# The docs site: the README and docs/*.md from this repository, as pages at
# /docs, beside the demo they describe. Nothing to build: each file is turned
# into HTML once, on first view, and kept for the life of the process.
module Docs
  ROOT = File.expand_path("..", __dir__)
  REPO = "https://github.com/johannesdwicahyo/wibawa"
  PAGES = {
    "" => [ "Guide", "README.md" ],
    "components" => [ "Components", "docs/components.md" ],
    "tokens" => [ "Design tokens", "docs/tokens.md" ],
    "benchmark" => [ "Benchmark", "docs/benchmark.md" ]
  }.freeze
  # Files a page may show: its screenshots and the logo, nothing else from the repository.
  ASSETS = %r{\A(docs/screenshots|design/logo)/[\w.-]+\.(png|svg)\z}

  Page = Struct.new(:key, :title, :html, :toc)

  def self.page(key)
    @pages ||= {}
    @pages[key] ||= begin
      title, file = PAGES.fetch(key)
      doc = Nokogiri::HTML5.fragment(Kramdown::Document.new(File.read(File.join(ROOT, file)), input: "GFM", hard_wrap: false,
                                                                                               syntax_highlighter: "rouge").to_html)
      doc.css("[href]").each { |node| node["href"] = link(node["href"], file) }
      doc.css("[src]").each { |node| node["src"] = link(node["src"], file) }
      doc.css("[srcset]").each { |node| node["srcset"] = link(node["srcset"], file) }
      doc.css("table").each { |table| table.wrap(%(<div class="table"></div>)) }
      toc = doc.css("h2[id], h3[id]").map { |heading| [ heading.name, heading["id"], heading.text ] }
      Page.new(key, title, doc.to_html, toc)
    end
  end

  # A link as written in the Markdown, made to work here: another doc becomes
  # its page, a screenshot or logo is served by this app, and anything else in
  # the repository opens on GitHub.
  def self.link(target, from)
    return target if target.start_with?("#", "http:", "https:", "mailto:")

    path, anchor = target.split("#", 2)
    resolved = File.expand_path(path, File.join(ROOT, File.dirname(from))).delete_prefix("#{ROOT}/")
    page = PAGES.find { |_key, (_title, file)| file == resolved }&.first
    url = if page then "/docs#{"/#{page}" unless page.empty?}"
    elsif resolved.match?(ASSETS) then "/docs/files/#{resolved}"
    else "#{REPO}/#{File.directory?(File.join(ROOT, resolved)) ? 'tree' : 'blob'}/main/#{resolved}"
    end
    anchor ? "#{url}##{anchor}" : url
  end

  def self.highlight_css
    @highlight_css ||= Rouge::Themes::Github.render(scope: ".doc .highlight") + "\n" +
                       "@media (prefers-color-scheme: dark) {\n#{Rouge::Themes::Github.mode(:dark).render(scope: '.doc .highlight')}\n}"
  end

  class Controller < ActionController::Base
    def show
      @page = Docs.page(params[:page].to_s)
      render inline: File.read(File.expand_path("docs.html.erb", __dir__)), layout: false
    rescue KeyError
      head :not_found
    end

    def file
      path = params[:path].to_s
      return head(:not_found) unless path.match?(Docs::ASSETS) && File.file?(File.join(Docs::ROOT, path))

      expires_in 1.day, public: true
      send_file File.join(Docs::ROOT, path), disposition: "inline"
    end
  end
end
