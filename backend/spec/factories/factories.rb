FactoryBot.define do
  factory :user do
    sequence(:email) { |n| "user#{n}@example.com" }
    name { "Test User" }
    password { "Password123!" }

    transient do
      role_keys { [] }
      departments { [] }
      countries { [] }
    end

    after(:create) do |user, ctx|
      user.roles = Role.where(key: ctx.role_keys) if ctx.role_keys.any?
      ctx.departments.each { |d| user.access_scopes.create!(scope_type: :department, department: d) }
      ctx.countries.each { |c| user.access_scopes.create!(scope_type: :country, country_code: c) }
    end

    AccessControl::Matrix::ROLES.each_key do |key|
      trait(key.to_sym) { role_keys { [ key ] } }
    end
  end

  factory :department do
    sequence(:name) { |n| "Department #{n}" }
    sequence(:code) { |n| "D#{n}" }
  end

  factory :designation do
    department
    sequence(:name) { |n| "Designation #{n}" }
    level { 2 }
  end

  factory :employee do
    department
    designation { association :designation, department: }
    sequence(:employee_code) { |n| "E#{n.to_s.rjust(5, '0')}" }
    sequence(:email) { |n| "employee#{n}@example.com" }
    first_name { "Emp" }
    sequence(:last_name) { |n| "Loyee#{n}" }
    country_code { "IN" }
  end

  factory :compensation do
    employee
    annual_ctc { 1_200_000 }
    currency { employee.country_code == "IN" ? "INR" : "USD" }
    effective_from { Date.new(2026, 4, 1) }
    status { "pending" }
    salary_structure { employee.country_code == "IN" ? PayrollFixtures.standard_structure! : nil }
    association :created_by, factory: :user

    trait :approved do
      status { "approved" }
      association :approved_by, factory: :user
      approved_at { Time.current }
    end
  end

  factory :statutory_rule_set do
    country_code { "IN" }
    financial_year { "2026-27" }
    sequence(:version)
    status { "draft" }
    params { PayrollFixtures.rules_params }
  end
end
