# The hosted Wibawa demo (demo/), as Wokku builds it from this repository.
# Not part of the gem. To try the image locally:
#   docker build -t wibawa-demo .
#   docker run -p 5000:5000 -e DATABASE_URL=postgres://... -e SECRET_KEY_BASE=$(openssl rand -hex 64) wibawa-demo
FROM ruby:3.4-slim

RUN apt-get update -qq && apt-get install -y --no-install-recommends build-essential && rm -rf /var/lib/apt/lists/*

WORKDIR /app
ENV BUNDLE_GEMFILE=/app/demo/Gemfile

# The bundle first, so a change to the code alone reuses this layer.
COPY wibawa.gemspec ./
COPY lib/wibawa/version.rb lib/wibawa/
COPY demo/Gemfile demo/Gemfile.lock demo/
RUN bundle install --jobs 4 && rm -rf /usr/local/bundle/cache

COPY . .

ENV RAILS_ENV=production WIBAWA_DEMO_HOSTED=1 PORT=5000
EXPOSE 5000
CMD ["sh", "-c", "exec bundle exec puma demo/config.ru -p ${PORT} -t 3:3"]
