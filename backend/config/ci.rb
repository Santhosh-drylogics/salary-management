# Local quality gate. Run with bin/ci (or bin/check at the repository root,
# which also checks the frontend). There is no remote CI server.

CI.run do
  step "Setup", "bin/setup --skip-server"

  step "Tests: RSpec", "bundle exec rspec"

  step "Style: Ruby", "bin/rubocop"

  step "Security: Gem audit", "bin/bundler-audit"
  step "Security: Brakeman code analysis", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
end
