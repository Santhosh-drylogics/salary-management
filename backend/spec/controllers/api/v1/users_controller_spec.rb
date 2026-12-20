require "rails_helper"

RSpec.describe Api::V1::UsersController do
  let(:engineering) { build_stubbed(:department, name: "Engineering") }
  let(:hr) { Role.new(id: 1, key: "hr_manager", name: "HR Manager") }
  let(:payroll) { Role.new(id: 2, key: "payroll_admin", name: "Payroll Admin") }
  let(:dept_scope) { AccessScope.new(id: 7, scope_type: "department", department: engineering) }
  let(:country_scope) { AccessScope.new(id: 8, scope_type: "country", country_code: "IN") }
  let(:user) { build_stubbed(:user, name: "Asha", email: "asha@example.com", active: true) }
  let(:relation) { chain_double([ user ]) }

  before do
    sign_in
    permit_all!(scope_result: relation)
    allow(AuditLogger).to receive(:log)
    allow(relation).to receive(:find).with(user.id.to_s).and_return(user)
    allow(user).to receive_messages(roles: [ hr ], access_scopes: [ dept_scope, country_scope ], reload: user)
  end

  describe "GET #index" do
    it "renders the scoped users by name with roles and access scopes" do
      get :index

      expect(controller).to have_received(:authorize).with(User)
      expect(relation).to have_received(:includes).with(:roles, access_scopes: :department)
      expect(relation).to have_received(:order).with(:name)
      expect(json["data"]).to eq([ {
        "id" => user.id, "name" => "Asha", "email" => "asha@example.com", "active" => true,
        "roles" => [ { "key" => "hr_manager", "name" => "HR Manager" } ],
        "access_scopes" => [
          { "id" => 7, "scope_type" => "department", "department_id" => engineering.id, "department_name" => "Engineering",
            "country_code" => nil },
          { "id" => 8, "scope_type" => "country", "department_id" => nil, "department_name" => nil, "country_code" => "IN" }
        ]
      } ])
      expect(json["data"].first.keys).not_to include("password_digest")
    end
  end

  describe "GET #show" do
    it "renders the user found in the policy scope" do
      get :show, params: { id: user.id }

      expect(controller).to have_received(:authorize).with(user)
      expect(json).to include("id" => user.id, "email" => "asha@example.com")
    end

    it "returns 404 outside the scope" do
      allow(relation).to receive(:find).with("0").and_raise(ActiveRecord::RecordNotFound)

      get :show, params: { id: 0 }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "POST #create" do
    let(:attributes) { { "name" => "Ravi", "email" => "ravi@example.com", "password" => "Secret123!", "active" => "true" } }

    it "creates from permitted params only, audits the email (not the password) and returns 201" do
      allow(User).to receive(:create!).and_return(user)

      post :create, params: { user: attributes.merge("password_digest" => "x", "role_keys" => [ "super_admin" ]) }

      expect(User).to have_received(:create!) { |attrs| expect(attrs.to_h).to eq(attributes) }
      expect(AuditLogger).to have_received(:log).with(action: "user.create", resource: user, metadata: { email: "asha@example.com" })
      expect(response).to have_http_status(:created)
      expect(json.keys).not_to include("password", "password_digest")
    end

    it "returns 403 without creating when the policy refuses" do
      forbid!(query: "create?")
      allow(User).to receive(:create!)

      post :create, params: { user: attributes }

      expect(response).to have_http_status(:forbidden)
      expect(User).not_to have_received(:create!)
    end

    it "returns 422 when validation fails" do
      allow(User).to receive(:create!).and_raise(ActiveRecord::RecordInvalid.new(with_errors(User.new, email: "is invalid")))

      post :create, params: { user: { email: "nope" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(json["details"]).to eq("email" => [ "is invalid" ])
    end
  end

  describe "PATCH #update" do
    it "updates with permitted params and audits only the names of changed fields" do
      allow(user).to receive(:update!)
      allow(user).to receive(:saved_changes)
        .and_return("name" => %w[Asha Ash], "password_digest" => %w[a b], "updated_at" => [ 1, 2 ])

      patch :update, params: { id: user.id, user: { name: "Ash", password: "NewSecret1!", email_verified: true } }

      expect(user).to have_received(:update!) { |attrs| expect(attrs.to_h).to eq("name" => "Ash", "password" => "NewSecret1!") }
      expect(AuditLogger).to have_received(:log).with(action: "user.update", resource: user, metadata: { changes: [ "name" ] })
      expect(response).to have_http_status(:ok)
    end

    it "returns 400 without a user key" do
      patch :update, params: { id: user.id, name: "Ash" }

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "DELETE #destroy" do
    it "destroys, audits and returns 204" do
      allow(user).to receive(:destroy!)

      delete :destroy, params: { id: user.id }

      expect(user).to have_received(:destroy!)
      expect(AuditLogger).to have_received(:log).with(action: "user.destroy", resource: user, metadata: { email: "asha@example.com" })
      expect(response).to have_http_status(:no_content)
    end

    it "returns 403 when the policy refuses" do
      forbid!(query: "destroy?")
      allow(user).to receive(:destroy!)

      delete :destroy, params: { id: user.id }

      expect(response).to have_http_status(:forbidden)
      expect(user).not_to have_received(:destroy!)
    end
  end

  describe "PUT #roles" do
    let(:policy) { instance_double(UserPolicy, assign_roles?: true) }
    let(:role_lookup) { double("roles with permissions") }

    before do
      allow(Role).to receive(:includes).with(:permissions).and_return(role_lookup)
      allow(role_lookup).to receive(:where).with(key: %w[payroll_admin]).and_return([ payroll ])
      allow(controller).to receive(:policy).with(user).and_return(policy)
      allow(user).to receive(:roles=) { |roles| allow(user).to receive(:roles).and_return(roles) }
      allow(AuditLogger).to receive(:denied)
    end

    it "replaces the roles, audits before/after and renders the reloaded user" do
      put :roles, params: { id: user.id, role_keys: %w[payroll_admin] }

      expect(controller).to have_received(:authorize).with(user, :update?)
      expect(policy).to have_received(:assign_roles?).with([ payroll ])
      expect(user).to have_received(:roles=).with([ payroll ])
      expect(AuditLogger).to have_received(:log)
        .with(action: "user.roles.update", resource: user, metadata: { before: %w[hr_manager], after: %w[payroll_admin] })
      expect(json["roles"]).to eq([ { "key" => "payroll_admin", "name" => "Payroll Admin" } ])
    end

    it "accepts duplicate keys" do
      allow(role_lookup).to receive(:where).with(key: %w[payroll_admin payroll_admin]).and_return([ payroll ])

      put :roles, params: { id: user.id, role_keys: %w[payroll_admin payroll_admin] }

      expect(response).to have_http_status(:ok)
    end

    it "returns 404 when a role key does not exist" do
      allow(role_lookup).to receive(:where).with(key: %w[payroll_admin ghost]).and_return([ payroll ])

      put :roles, params: { id: user.id, role_keys: %w[payroll_admin ghost] }

      expect(response).to have_http_status(:not_found)
      expect(user).not_to have_received(:roles=)
    end

    it "returns 403 and audits when the actor may not grant those roles' permissions" do
      allow(policy).to receive(:assign_roles?).and_return(false)

      put :roles, params: { id: user.id, role_keys: %w[payroll_admin] }

      expect(response).to have_http_status(:forbidden)
      expect(user).not_to have_received(:roles=)
      expect(AuditLogger).to have_received(:denied).with(hash_including(resource: user, metadata: hash_including(query: "assign_roles?")))
    end

    it "returns 400 without role_keys" do
      put :roles, params: { id: user.id }

      expect(response).to have_http_status(:bad_request)
    end
  end

  describe "PUT #access_scopes" do
    let(:new_scope) { AccessScope.new(id: 9, scope_type: "country", country_code: "US") }
    let(:current_scopes) { double("access scopes", destroy_all: true, create!: true) }

    before do
      allow(User).to receive(:transaction).and_yield
      allow(current_scopes).to receive(:map) { |&block| [ dept_scope, country_scope ].map(&block) }
      allow(user).to receive(:access_scopes).and_return(current_scopes)
      allow(user).to receive(:reload) do
        allow(user).to receive(:access_scopes).and_return([ new_scope ])
        user
      end
    end

    it "replaces the scopes in a transaction with permitted attributes, and audits before/after" do
      put :access_scopes, params: { id: user.id, access_scopes: [ { scope_type: "country", country_code: "US", user_id: 1 } ] }

      expect(controller).to have_received(:authorize).with(user, :update?)
      expect(User).to have_received(:transaction)
      expect(current_scopes).to have_received(:destroy_all)
      expect(current_scopes).to have_received(:create!).with("scope_type" => "country", "country_code" => "US")
      expect(AuditLogger).to have_received(:log).with(
        action: "user.access_scopes.update", resource: user,
        metadata: { before: [ "country:IN", "department:#{engineering.id}" ], after: [ "country:US" ] }
      )
      expect(json["access_scopes"]).to eq([ { "id" => 9, "scope_type" => "country", "department_id" => nil,
                                              "department_name" => nil, "country_code" => "US" } ])
    end

    it "permits department scopes" do
      put :access_scopes, params: { id: user.id, access_scopes: [ { scope_type: "department", department_id: "3" } ] }

      expect(current_scopes).to have_received(:create!).with("scope_type" => "department", "department_id" => "3")
    end

    it "returns 422 when a scope is invalid" do
      allow(current_scopes).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid.new(with_errors(AccessScope.new, country_code: "is invalid")))

      put :access_scopes, params: { id: user.id, access_scopes: [ { scope_type: "country", country_code: "X" } ] }

      expect(response).to have_http_status(:unprocessable_content)
      expect(AuditLogger).not_to have_received(:log)
    end

    it "returns 400 without access_scopes (an empty list counts as missing)" do
      put :access_scopes, params: { id: user.id, access_scopes: [] }

      expect(response).to have_http_status(:bad_request)
    end
  end
end
