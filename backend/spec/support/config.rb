RSpec::Matchers.define_negated_matcher :not_change, :change
RSpec::Matchers.define_negated_matcher :exclude, :include

RSpec.configure do |config|
  config.infer_spec_type_from_file_location!
  config.include FactoryBot::Syntax::Methods
  config.include AuthHelpers, type: :request
  config.include ActiveSupport::Testing::TimeHelpers
  config.before(:suite) { AccessControl::Seeder.call } # roles are reference data
  config.before { Api::V1::SessionsController::LIMITER_STORE.clear }
  config.after { Current.reset }
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end
