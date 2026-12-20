# Local quality gate. Run with bin/ci (or bin/check at the repository root,
# which also checks the frontend). There is no remote CI server.

CI.run do
  step "Setup", "bin/setup --skip-server"

  # The unit suite alone must cover 100% of lines and 90% of branches in app/
  # (docs/ARCHITECTURE.md § Testing strategy); request specs run on top.
  step "Tests: unit (coverage gate)",
       "COVERAGE=1 COVERAGE_MIN_LINE=${COVERAGE_MIN_LINE:-100} COVERAGE_MIN_BRANCH=${COVERAGE_MIN_BRANCH:-90} " \
       "bundle exec rspec --exclude-pattern 'spec/requests/**/*_spec.rb'"
  step "Tests: integration (requests)", "bundle exec rspec spec/requests"

  step "Style: Ruby", "bin/rubocop"

  step "Security: Gem audit", "bin/bundler-audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
end
