# Pure unit specs run no SQL at all: records are build_stubbed or doubles.
# Layers listed here are pure by directory (docs/ARCHITECTURE.md § Testing
# strategy); any example can opt in with `pure: true`.
module PureSpec
  DIRS = %w[domain policies serializers controllers jobs].freeze
  IGNORED = /\A\s*(BEGIN|COMMIT|ROLLBACK|SAVEPOINT|RELEASE SAVEPOINT|ROLLBACK TO SAVEPOINT)\b/i

  class SqlRan < StandardError; end
end

RSpec.configure do |config|
  PureSpec::DIRS.each do |dir|
    config.define_derived_metadata(file_path: %r{/spec/#{dir}/}) { |meta| meta[:pure] = true unless meta.key?(:pure) }
  end

  config.around(:each, :pure) do |example|
    queries = []
    counter = lambda do |*, payload|
      next if payload[:name] == "SCHEMA" || payload[:cached] || payload[:sql].match?(PureSpec::IGNORED)

      queries << payload[:sql]
    end
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { example.run }
    next if queries.empty? || example.exception

    raise PureSpec::SqlRan, "pure spec ran #{queries.size} SQL quer#{queries.size == 1 ? 'y' : 'ies'}:\n  " +
                            queries.first(5).join("\n  ")
  end
end
