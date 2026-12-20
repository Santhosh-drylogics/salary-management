# Development image for the Rails API (used by docker-compose.yml).
FROM ruby:3.4-slim

RUN apt-get update -qq \
 && apt-get install -y --no-install-recommends build-essential libpq-dev libyaml-dev postgresql-client git \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# The official image sets BUNDLE_PATH/BUNDLE_APP_CONFIG to /usr/local/bundle,
# so the host's .bundle/config (vendor/bundle) is ignored inside the container.
COPY Gemfile Gemfile.lock ./
RUN bundle install --jobs 4

COPY . .

EXPOSE 3000
ENTRYPOINT ["bin/docker-entrypoint"]
CMD ["bin/rails", "server", "-b", "0.0.0.0", "-p", "3000"]
